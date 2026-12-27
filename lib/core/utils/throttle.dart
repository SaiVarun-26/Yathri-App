import 'dart:async';

/// Passes the first event on at once, then at most one every [gap], always
/// finishing with the latest. Keeps a busy live feed from redrawing the screen
/// for every single record.
StreamTransformer<T, T> atMostEvery<T>(Duration gap) => StreamTransformer.fromBind((source) {
      late final StreamController<T> out;
      StreamSubscription<T>? input;
      Timer? timer;
      T? latest;
      var waiting = false;

      void emit(T event) {
        out.add(event);
        timer = Timer(gap, () {
          timer = null;
          if (!waiting) return;
          waiting = false;
          emit(latest as T);
        });
      }

      out = StreamController<T>(
        onListen: () => input = source.listen(
          (event) {
            if (timer == null) return emit(event);
            latest = event;
            waiting = true;
          },
          onError: out.addError,
          onDone: () {
            timer?.cancel();
            if (waiting) out.add(latest as T);
            out.close();
          },
        ),
        onPause: () => input?.pause(),
        onResume: () => input?.resume(),
        onCancel: () {
          timer?.cancel();
          return input?.cancel();
        },
      );
      return out.stream;
    });
