// Gives an account access to the Government portal, or takes it away.
//
//   cd tool/admin && npm install
//   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json \
//     node set-admin.mjs officer@example.gov.in
//   … node set-admin.mjs officer@example.gov.in --remove
//
// Create the account first in Firebase console > Authentication > Users. The
// service account key comes from Project settings > Service accounts. Keep it
// outside this folder and never commit it: it can read the whole database.
import { applicationDefault, initializeApp } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';

const [email, flag] = process.argv.slice(2);
if (!email || !email.includes('@') || (flag && flag !== '--remove')) {
  console.error('Usage: node set-admin.mjs <email> [--remove]');
  process.exit(1);
}

initializeApp({ credential: applicationDefault() });
const auth = getAuth();

try {
  const user = await auth.getUserByEmail(email);
  const { admin: _, ...rest } = user.customClaims ?? {};
  const remove = flag === '--remove';
  await auth.setCustomUserClaims(user.uid, remove ? rest : { ...rest, admin: true });
  // Stops new sessions. A page that is already open keeps working until its
  // token runs out, which takes at most an hour.
  if (remove) await auth.revokeRefreshTokens(user.uid);
  console.log(remove ? `Removed portal access from ${email}. Open sessions end within an hour.` : `${email} can now use the portal.`);
} catch (error) {
  console.error(error.code === 'auth/user-not-found' ? `No account exists for ${email}.` : error.message);
  process.exit(1);
}
