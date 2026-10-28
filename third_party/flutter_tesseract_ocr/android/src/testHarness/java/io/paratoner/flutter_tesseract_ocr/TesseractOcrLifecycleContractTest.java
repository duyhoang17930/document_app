package io.paratoner.flutter_tesseract_ocr;

import java.io.File;
import java.util.Collections;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;

/** JDK-only deterministic contract tests; run via tool/run_native_lifecycle_tests.ps1. */
public final class TesseractOcrLifecycleContractTest {
  public static void main(String[] args) throws Throwable {
    testSameLanguageReuseAndSwitchDisposalOrder();
    testFailedInitializationIsRecycledAndCanRetry();
    testRecognitionAndStopExceptionsReleaseTheHandle();
    testRecycleFailureRetainsOwnershipAndBlocksReplacement();
    testWorkerSerializesRequestsAndCompletesOnce();
    testDetachWaitsForActiveRequestAndDropsPendingWork();
    testSessionRejectsThreadHandoff();
    System.out.println("6 native OCR lifecycle contract groups passed.");
  }

  private static void testSameLanguageReuseAndSwitchDisposalOrder() throws Throwable {
    FakeFactory factory = new FakeFactory();
    TesseractSession session = new TesseractSession(factory);
    recognize(session, "eng");
    recognize(session, "eng");
    assertEquals(1, factory.created.size(), "same language reuses a handle");
    assertEquals(2, factory.created.get(0).stopCount, "each image is stopped");

    recognize(session, "vie");
    assertEquals(1, factory.created.get(0).recycleCount, "old language recycled");
    assertEquals("recycle:eng", factory.events.get(2), "old handle is disposed before replacement");
    assertEquals("create:2", factory.events.get(3), "new handle is created after disposal");
    assertEquals("init:vie", factory.events.get(4), "new handle initializes requested language");

    session.close();
    session.close();
    assertEquals(1, factory.created.get(1).recycleCount, "close is idempotent");
  }

  private static void testFailedInitializationIsRecycledAndCanRetry() throws Throwable {
    FakeFactory factory = new FakeFactory();
    FakeApi rejected = new FakeApi(factory.events);
    rejected.initResult = false;
    FakeApi accepted = new FakeApi(factory.events);
    factory.next(rejected);
    factory.next(accepted);
    TesseractSession session = new TesseractSession(factory);

    try {
      recognize(session, "missing_language");
      throw new AssertionError("failed init unexpectedly succeeded");
    } catch (TesseractSession.InitializationException expected) {
      assertEquals(1, rejected.recycleCount, "failed candidate is explicitly recycled");
    }

    recognize(session, "eng");
    assertEquals(1, accepted.imageCount, "retry gets a fresh initialized handle");
    session.close();
    assertEquals(1, accepted.recycleCount, "retry handle is released on close");
  }

  private static void testRecognitionAndStopExceptionsReleaseTheHandle() throws Throwable {
    FakeFactory recognitionFactory = new FakeFactory();
    FakeApi recognitionFailure = new FakeApi(recognitionFactory.events);
    recognitionFailure.textFailure = new IllegalStateException("synthetic OCR failure");
    FakeApi retry = new FakeApi(recognitionFactory.events);
    recognitionFactory.next(recognitionFailure);
    recognitionFactory.next(retry);
    TesseractSession recognitionSession = new TesseractSession(recognitionFactory);
    try {
      recognize(recognitionSession, "eng");
      throw new AssertionError("synthetic OCR failure was not propagated");
    } catch (IllegalStateException expected) {
      assertEquals("synthetic OCR failure", expected.getMessage(), "original OCR error preserved");
    }
    assertEquals(1, recognitionFailure.stopCount, "stop runs after recognition throws");
    assertEquals(1, recognitionFailure.recycleCount, "failed recognition handle recycled");
    recognize(recognitionSession, "eng");
    recognitionSession.close();
    assertEquals(1, retry.recycleCount, "retry handle recycled exactly once");

    FakeFactory stopFactory = new FakeFactory();
    FakeApi stopFailure = new FakeApi(stopFactory.events);
    stopFailure.stopFailure = new IllegalStateException("synthetic stop failure");
    stopFactory.next(stopFailure);
    TesseractSession stopSession = new TesseractSession(stopFactory);
    try {
      recognize(stopSession, "eng");
      throw new AssertionError("synthetic stop failure was not propagated");
    } catch (IllegalStateException expected) {
      assertEquals("synthetic stop failure", expected.getMessage(), "stop error propagated");
    }
    assertEquals(1, stopFailure.recycleCount, "stop failure still releases handle");
    stopSession.close();
    assertEquals(1, stopFailure.recycleCount, "failed handle is not double-recycled");
  }

  private static void testRecycleFailureRetainsOwnershipAndBlocksReplacement() throws Throwable {
    FakeFactory factory = new FakeFactory();
    FakeApi api = new FakeApi(factory.events);
    api.recycleFailure = new IllegalStateException("synthetic recycle failure");
    factory.next(api);
    TesseractSession session = new TesseractSession(factory);
    recognize(session, "eng");

    try {
      recognize(session, "vie");
      throw new AssertionError("recycle failure was not propagated");
    } catch (IllegalStateException expected) {
      assertEquals("synthetic recycle failure", expected.getMessage(), "recycle failure propagated");
    }
    assertEquals(1, factory.created.size(), "no replacement is published after failed disposal");
    try {
      recognize(session, "eng");
      throw new AssertionError("session reused an uncertain native handle");
    } catch (IllegalStateException expected) {
      assertEquals(1, api.recycleCount, "uncertain handle is not double-recycled");
    }
    try {
      session.close();
      throw new AssertionError("close hid the failed disposal state");
    } catch (IllegalStateException expected) {
      assertEquals(1, api.recycleCount, "close does not issue a second native recycle");
    }
  }

  private static void testWorkerSerializesRequestsAndCompletesOnce() throws Throwable {
    FakeFactory factory = new FakeFactory();
    TesseractSession session = new TesseractSession(factory);
    OcrNativeWorker worker = newWorker(session);
    CountDownLatch callbacks = new CountDownLatch(3);
    AtomicInteger completionCount = new AtomicInteger();
    OcrNativeWorker.Callback callback = new OcrNativeWorker.Callback() {
      @Override
      public void onSuccess(String text) {
        completionCount.incrementAndGet();
        callbacks.countDown();
      }

      @Override
      public void onError(String code, String message, String details) {
        throw new AssertionError("unexpected native request error: " + code + " " + message);
      }
    };
    for (int index = 0; index < 3; index++) {
      assertTrue(worker.submit(request("eng"), callback), "request accepted");
    }
    assertTrue(callbacks.await(10, TimeUnit.SECONDS), "all serialized requests complete");
    assertEquals(1, factory.created.size(), "one handle reused for same-language requests");
    assertEquals(3, factory.created.get(0).imageCount, "all requests reached native session");
    assertEquals(3, completionCount.get(), "one completion per request");
    worker.retire();
    assertTrue(factory.created.get(0).recycled.await(10, TimeUnit.SECONDS), "retire recycles handle");
    assertEquals(1, factory.created.get(0).recycleCount, "worker cleanup recycles once");
  }

  private static void testDetachWaitsForActiveRequestAndDropsPendingWork() throws Throwable {
    FakeFactory factory = new FakeFactory();
    FakeApi active = new FakeApi(factory.events);
    active.blockRecognition = true;
    factory.next(active);
    OcrNativeWorker worker = newWorker(new TesseractSession(factory));
    AtomicInteger callbacks = new AtomicInteger();
    OcrNativeWorker.Callback callback = new OcrNativeWorker.Callback() {
      @Override
      public void onSuccess(String text) {
        callbacks.incrementAndGet();
      }

      @Override
      public void onError(String code, String message, String details) {
        callbacks.incrementAndGet();
      }
    };

    assertTrue(worker.submit(request("eng"), callback), "active request accepted");
    assertTrue(active.recognitionEntered.await(10, TimeUnit.SECONDS), "native request starts");
    assertTrue(worker.submit(request("vie"), callback), "pending request accepted");
    worker.retire();
    assertEquals(0, active.recycleCount, "active handle is not recycled during recognition");
    active.releaseRecognition.countDown();

    assertTrue(active.recycled.await(10, TimeUnit.SECONDS), "cleanup follows active request");
    assertEquals(1, active.imageCount, "queued request is discarded at detach");
    assertEquals(1, active.recycleCount, "active handle recycled exactly once");
    assertEquals(0, callbacks.get(), "detached engine receives no late callback");
  }

  private static void testSessionRejectsThreadHandoff() throws Throwable {
    FakeFactory factory = new FakeFactory();
    TesseractSession session = new TesseractSession(factory);
    recognize(session, "eng");
    AtomicReference<Throwable> crossThreadFailure = new AtomicReference<>();
    Thread other = new Thread(() -> {
      try {
        session.close();
      } catch (Throwable error) {
        crossThreadFailure.set(error);
      }
    });
    other.start();
    other.join();
    assertTrue(crossThreadFailure.get() instanceof IllegalStateException,
        "native handle cannot migrate to another thread");
    session.close();
    assertEquals(1, factory.created.get(0).recycleCount, "owner thread can close the session");
  }

  private static void recognize(TesseractSession session, String language) throws Throwable {
    session.recognize(
        "synthetic.png",
        "synthetic-tessdata",
        language,
        Collections.<String, String>emptyMap(),
        3,
        false);
  }

  private static OcrNativeWorker.Request request(String language) {
    return new OcrNativeWorker.Request(
        "synthetic.png",
        "synthetic-tessdata",
        language,
        Collections.<String, String>emptyMap(),
        3,
        false);
  }

  private static OcrNativeWorker newWorker(TesseractSession session) {
    return new OcrNativeWorker(
        session,
        new OcrNativeWorker.CallbackDispatcher() {
          @Override
          public void dispatch(Runnable callback) {
            callback.run();
          }
        },
        new OcrNativeWorker.ErrorReporter() {
          @Override
          public void report(String message, Throwable error) {
            throw new AssertionError(message, error);
          }
        });
  }

  private static void assertTrue(boolean value, String message) {
    if (!value) throw new AssertionError(message);
  }

  private static void assertEquals(Object expected, Object actual, String message) {
    if (expected == null ? actual != null : !expected.equals(actual)) {
      throw new AssertionError(message + ": expected " + expected + ", got " + actual);
    }
  }

  private static final class FakeFactory implements TesseractSession.ApiFactory {
    final java.util.List<FakeApi> created = new java.util.ArrayList<>();
    final java.util.List<String> events = new java.util.ArrayList<>();
    private final java.util.ArrayDeque<FakeApi> supplied = new java.util.ArrayDeque<>();

    void next(FakeApi api) {
      supplied.addLast(api);
    }

    @Override
    public TesseractSession.NativeApi create() {
      FakeApi api = supplied.isEmpty() ? new FakeApi(events) : supplied.removeFirst();
      created.add(api);
      events.add("create:" + created.size());
      return api;
    }
  }

  private static final class FakeApi implements TesseractSession.NativeApi {
    final java.util.List<String> events;
    final CountDownLatch recognitionEntered = new CountDownLatch(1);
    final CountDownLatch releaseRecognition = new CountDownLatch(1);
    final CountDownLatch recycled = new CountDownLatch(1);
    boolean initResult = true;
    boolean blockRecognition;
    Throwable textFailure;
    RuntimeException stopFailure;
    RuntimeException recycleFailure;
    int stopCount;
    int recycleCount;
    int imageCount;

    FakeApi(java.util.List<String> events) {
      this.events = events;
    }

    @Override
    public boolean init(String dataPath, String language) {
      events.add("init:" + language);
      return initResult;
    }

    @Override
    public void setVariable(String name, String value) {}

    @Override
    public void setPageSegMode(int mode) {}

    @Override
    public void setImage(File imageFile) {
      imageCount++;
    }

    @Override
    public String getUtf8Text() {
      recognitionEntered.countDown();
      if (blockRecognition) {
        try {
          if (!releaseRecognition.await(10, TimeUnit.SECONDS)) {
            throw new AssertionError("blocked native job was not released");
          }
        } catch (InterruptedException error) {
          Thread.currentThread().interrupt();
          throw new IllegalStateException(error);
        }
      }
      if (textFailure != null) throw new IllegalStateException(textFailure.getMessage());
      return "synthetic OCR text";
    }

    @Override
    public String getHocrText(int pageNumber) {
      return "<html>synthetic</html>";
    }

    @Override
    public void stop() {
      stopCount++;
      if (stopFailure != null) throw stopFailure;
    }

    @Override
    public void recycle() {
      recycleCount++;
      events.add("recycle:" + (createdLanguage()));
      if (recycleFailure != null) throw recycleFailure;
      recycled.countDown();
    }

    private String createdLanguage() {
      for (int index = events.size() - 1; index >= 0; index--) {
        String event = events.get(index);
        if (event.startsWith("init:")) return event.substring("init:".length());
      }
      return "unknown";
    }
  }
}
