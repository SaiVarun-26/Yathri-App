// Creates the demo accounts in demo-accounts.json, for showing the portal.
//
//   cd tool/admin && npm install
//   GOOGLE_APPLICATION_CREDENTIALS=/path/to/service-account.json node seed-demo.mjs
//   … node seed-demo.mjs --remove
//
// No password is kept in this repository. Set DEMO_PASSWORD to choose one, or
// each account gets a random one, printed once. Demo accounts read the same
// trips as real officers, so remove them before real trips arrive.
import { randomBytes } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';
import { checked, connect, save } from './officers.mjs';

export const demoAccounts = () =>
  JSON.parse(readFileSync(new URL('demo-accounts.json', import.meta.url), 'utf8')).map(checked);

if (import.meta.url === pathToFileURL(process.argv[1] ?? '').href) {
  const [flag] = process.argv.slice(2);
  if (flag && flag !== '--remove') {
    console.error('Usage: node seed-demo.mjs [--remove]');
    process.exit(1);
  }
  try {
    const auth = await connect();
    for (const account of demoAccounts()) {
      if (flag) {
        const { users } = await auth.getUsers([{ email: account.email }]);
        for (const u of users) await auth.deleteUser(u.uid);
        console.log(`${account.email}: ${users.length ? 'deleted' : 'not there'}`);
        continue;
      }
      const chosen = process.env.DEMO_PASSWORD;
      const password = chosen || randomBytes(12).toString('base64url');
      const { created } = await save(auth, account, { password, replace: true });
      console.log(`${account.email}: ${created ? 'created' : 'updated'}, ${account.region}, ${account.country}, ${chosen ? 'password from DEMO_PASSWORD' : `password ${password}`}`);
    }
  } catch (error) {
    console.error(error.message);
    process.exitCode = 1;
  }
}
