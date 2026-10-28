package io.paratoner.flutter_tesseract_ocr;

import java.io.File;
import java.util.Map;

/** Owns one TessBaseAPI handle. Every method must run on the same worker thread. */
final class TesseractSession {
  interface NativeApi {
    boolean init(String dataPath, String language);

    void setVariable(String name, String value);

    void setPageSegMode(int mode);

    void setImage(File imageFile);

    String getUtf8Text();

    String getHocrText(int pageNumber);

    void stop();

    void recycle();
  }

  interface ApiFactory {
    NativeApi create();
  }

  static final class InitializationException extends Exception {
    InitializationException(String message) {
      super(message);
    }
  }

  private final ApiFactory apiFactory;
  private NativeApi api;
  private NativeApi failedCandidate;
  private String language;
  private String dataPath;
  private Thread ownerThread;
  private boolean apiUsable;
  private boolean apiRecycleFailed;

  TesseractSession(ApiFactory apiFactory) {
    this.apiFactory = apiFactory;
  }

  String recognize(
      String imagePath,
      String requestedDataPath,
      String requestedLanguage,
      Map<String, String> variables,
      int pageSegMode,
      boolean hocr) throws Throwable {
    checkWorkerThread();
    ensureInitialized(requestedDataPath, requestedLanguage);

    final NativeApi activeApi = api;
    boolean imageWasSet = false;
    Throwable recognitionFailure = null;
    try {
      for (Map.Entry<String, String> variable : variables.entrySet()) {
        activeApi.setVariable(variable.getKey(), variable.getValue());
      }
      activeApi.setPageSegMode(pageSegMode);
      activeApi.setImage(new File(imagePath));
      imageWasSet = true;
      return hocr ? activeApi.getHocrText(0) : activeApi.getUtf8Text();
    } catch (Throwable failure) {
      recognitionFailure = failure;
      throw failure;
    } finally {
      Throwable stopFailure = null;
      if (imageWasSet) {
        try {
          activeApi.stop();
        } catch (Throwable failure) {
          stopFailure = failure;
        }
      }

      if (recognitionFailure != null) {
        if (stopFailure != null) recognitionFailure.addSuppressed(stopFailure);
        disposeAfterFailure(recognitionFailure);
      } else if (stopFailure != null) {
        disposeAfterFailure(stopFailure);
        throw stopFailure;
      }
    }
  }

  void close() throws Throwable {
    checkWorkerThread();
    disposeCurrent();
    if (failedCandidate != null) {
      throw new IllegalStateException(
          "A failed Tesseract initialization could not be recycled safely.");
    }
  }

  private void ensureInitialized(String requestedDataPath, String requestedLanguage)
      throws Throwable {
    if (failedCandidate != null) {
      throw new InitializationException(
          "A previous Tesseract initialization could not release its native handle.");
    }
    if (api != null
        && apiUsable
        && requestedLanguage.equals(language)
        && requestedDataPath.equals(dataPath)) {
      return;
    }

    // This runs on the single native worker, after the preceding OCR job has
    // stopped using the old handle.
    disposeCurrent();

    final NativeApi candidate = apiFactory.create();
    if (candidate == null) {
      throw new InitializationException("Tesseract API factory returned null.");
    }
    try {
      if (!candidate.init(requestedDataPath, requestedLanguage)) {
        throw new InitializationException(
            "Could not initialize Tesseract for language " + requestedLanguage + ".");
      }
    } catch (Throwable failure) {
      try {
        candidate.recycle();
      } catch (Throwable cleanupFailure) {
        failedCandidate = candidate;
        failure.addSuppressed(cleanupFailure);
      }
      throw failure;
    }

    // Publish only after init succeeds. No request can observe an uninitialized
    // or already-recycled handle.
    api = candidate;
    language = requestedLanguage;
    dataPath = requestedDataPath;
    apiUsable = true;
    apiRecycleFailed = false;
  }

  private void disposeAfterFailure(Throwable primaryFailure) {
    apiUsable = false;
    try {
      disposeCurrent();
    } catch (Throwable cleanupFailure) {
      primaryFailure.addSuppressed(cleanupFailure);
    }
  }

  private void disposeCurrent() throws Throwable {
    final NativeApi oldApi = api;
    if (oldApi == null) return;
    if (apiRecycleFailed) {
      throw new IllegalStateException(
          "TessBaseAPI recycle previously failed; refusing unsafe reuse or double recycle.");
    }
    try {
      oldApi.recycle();
    } catch (Throwable failure) {
      apiUsable = false;
      apiRecycleFailed = true;
      throw failure;
    }
    api = null;
    language = null;
    dataPath = null;
    apiUsable = false;
  }

  private void checkWorkerThread() {
    final Thread current = Thread.currentThread();
    if (ownerThread == null) {
      ownerThread = current;
    } else if (ownerThread != current) {
      throw new IllegalStateException("TesseractSession used from multiple threads.");
    }
  }
}
