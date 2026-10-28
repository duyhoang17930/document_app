package io.paratoner.flutter_tesseract_ocr;

import java.util.Collections;
import java.util.HashMap;
import java.util.Map;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ThreadFactory;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

/** Serializes native calls and retires the session on its owning worker thread. */
final class OcrNativeWorker {
  interface Callback {
    void onSuccess(String text);

    void onError(String code, String message, String details);
  }

  interface CallbackDispatcher {
    void dispatch(Runnable callback);
  }

  interface ErrorReporter {
    void report(String message, Throwable error);
  }

  static final class Request {
    final String imagePath;
    final String dataPath;
    final String language;
    final Map<String, String> variables;
    final int pageSegMode;
    final boolean hocr;

    Request(
        String imagePath,
        String dataPath,
        String language,
        Map<String, String> variables,
        int pageSegMode,
        boolean hocr) {
      this.imagePath = imagePath;
      this.dataPath = dataPath;
      this.language = language;
      this.variables = Collections.unmodifiableMap(new HashMap<>(variables));
      this.pageSegMode = pageSegMode;
      this.hocr = hocr;
    }
  }

  private static final AtomicInteger NEXT_WORKER_ID = new AtomicInteger();

  private final Object lifecycleLock = new Object();
  private final TesseractSession session;
  private final CallbackDispatcher callbackDispatcher;
  private final ErrorReporter errorReporter;
  private final ThreadPoolExecutor executor;
  private volatile boolean retired;

  OcrNativeWorker(
      TesseractSession session,
      CallbackDispatcher callbackDispatcher,
      ErrorReporter errorReporter) {
    this.session = session;
    this.callbackDispatcher = callbackDispatcher;
    this.errorReporter = errorReporter;
    final int workerId = NEXT_WORKER_ID.incrementAndGet();
    this.executor = new ThreadPoolExecutor(
        1,
        1,
        0L,
        TimeUnit.MILLISECONDS,
        new LinkedBlockingQueue<Runnable>(),
        new ThreadFactory() {
          @Override
          public Thread newThread(Runnable runnable) {
            Thread thread = new Thread(runnable, "flutter-tesseract-ocr-" + workerId);
            thread.setDaemon(true);
            return thread;
          }
        });
  }

  boolean submit(final Request request, final Callback callback) {
    synchronized (lifecycleLock) {
      if (retired) return false;
      try {
        executor.execute(new Runnable() {
          @Override
          public void run() {
            runRequest(request, callback);
          }
        });
        return true;
      } catch (RejectedExecutionException error) {
        return false;
      }
    }
  }

  void retire() {
    synchronized (lifecycleLock) {
      if (retired) return;
      retired = true;

      // Requests not yet using the native handle belong to the detached engine
      // and are discarded. The active request is left alone; cleanup is queued
      // after it so TessBaseAPI is never recycled while native OCR is running.
      executor.getQueue().clear();
      try {
        executor.execute(new Runnable() {
          @Override
          public void run() {
            try {
              session.close();
            } catch (Throwable error) {
              errorReporter.report("Failed to recycle TessBaseAPI on engine detach.", error);
            }
          }
        });
        executor.shutdown();
      } catch (RejectedExecutionException error) {
        errorReporter.report("Could not queue TessBaseAPI detach cleanup.", error);
        executor.shutdown();
      }
    }
  }

  boolean isRetired() {
    return retired;
  }

  private void runRequest(final Request request, final Callback callback) {
    if (retired) return;
    final AtomicBoolean delivered = new AtomicBoolean(false);
    try {
      final String text = session.recognize(
          request.imagePath,
          request.dataPath,
          request.language,
          request.variables,
          request.pageSegMode,
          request.hocr);
      dispatchResult(delivered, callback, new Runnable() {
        @Override
        public void run() {
          callback.onSuccess(text);
        }
      });
    } catch (Throwable error) {
      if (error instanceof VirtualMachineError
          || "java.lang.ThreadDeath".equals(error.getClass().getName())) {
        throw (Error) error;
      }
      final String code = error instanceof TesseractSession.InitializationException
          ? "ocr_initialization_failed"
          : "ocr_failed";
      final String message = error.getMessage() == null ? error.toString() : error.getMessage();
      dispatchResult(delivered, callback, new Runnable() {
        @Override
        public void run() {
          callback.onError(code, message, error.getClass().getName());
        }
      });
    }
  }

  private void dispatchResult(
      final AtomicBoolean delivered,
      final Callback callback,
      final Runnable completion) {
    if (retired) return;
    try {
      callbackDispatcher.dispatch(new Runnable() {
        @Override
        public void run() {
          if (retired || !delivered.compareAndSet(false, true)) return;
          completion.run();
        }
      });
    } catch (RuntimeException error) {
      errorReporter.report("Could not dispatch OCR MethodChannel result.", error);
    }
  }
}
