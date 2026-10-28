package io.paratoner.flutter_tesseract_ocr;

import android.os.Handler;
import android.os.Looper;
import android.util.Log;

import androidx.annotation.NonNull;

import com.googlecode.tesseract.android.TessBaseAPI;

import java.io.File;
import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.Map;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.MethodChannel.MethodCallHandler;
import io.flutter.plugin.common.MethodChannel.Result;

public class FlutterTesseractOcrPlugin implements FlutterPlugin, MethodCallHandler {
  private static final String TAG = "FlutterTesseractOcrPlugin";
  private static final int DEFAULT_PAGE_SEG_MODE = TessBaseAPI.PageSegMode.PSM_AUTO_OSD;
  private static final Handler MAIN_HANDLER = new Handler(Looper.getMainLooper());

  private final Object lifecycleLock = new Object();
  private MethodChannel channel;
  private OcrNativeWorker worker;

  @Override
  public void onAttachedToEngine(@NonNull FlutterPluginBinding flutterPluginBinding) {
    synchronized (lifecycleLock) {
      if (worker != null) worker.retire();
      if (channel != null) channel.setMethodCallHandler(null);
      worker = createWorker();
      BinaryMessenger messenger = flutterPluginBinding.getBinaryMessenger();
      channel = new MethodChannel(messenger, "flutter_tesseract_ocr");
      channel.setMethodCallHandler(this);
    }
  }

  @Override
  public void onDetachedFromEngine(@NonNull FlutterPluginBinding binding) {
    final MethodChannel detachedChannel;
    synchronized (lifecycleLock) {
      detachedChannel = channel;
      channel = null;
      if (worker != null) {
        worker.retire();
        worker = null;
      }
    }
    if (detachedChannel != null) detachedChannel.setMethodCallHandler(null);
  }

  @Override
  public void onMethodCall(final MethodCall call, final Result result) {
    if (!"extractText".equals(call.method) && !"extractHocr".equals(call.method)) {
      result.notImplemented();
      return;
    }

    final OcrNativeWorker.Request request;
    try {
      request = createRequest(call);
    } catch (IllegalArgumentException | ClassCastException error) {
      result.error("invalid_arguments", error.getMessage(), null);
      return;
    }

    final OcrNativeWorker activeWorker;
    synchronized (lifecycleLock) {
      activeWorker = worker;
    }
    if (activeWorker == null) {
      result.error("plugin_detached", "OCR plugin is not attached to an engine.", null);
      return;
    }

    final boolean accepted = activeWorker.submit(request, new OcrNativeWorker.Callback() {
      @Override
      public void onSuccess(String text) {
        result.success(text);
      }

      @Override
      public void onError(String code, String message, String details) {
        result.error(code, message, details);
      }
    });
    if (!accepted) {
      result.error("plugin_detached", "OCR plugin is no longer accepting requests.", null);
    }
  }

  private static OcrNativeWorker.Request createRequest(MethodCall call) {
    final String imagePath = requiredString(call, "imagePath");
    final String dataPath = requiredString(call, "tessData");
    String language = optionalString(call, "language");
    if (language == null || language.trim().isEmpty()) language = "eng";

    final Object rawArguments = call.argument("args");
    if (rawArguments != null && !(rawArguments instanceof Map)) {
      throw new IllegalArgumentException("OCR args must be a string map.");
    }
    final Map<String, String> variables = new LinkedHashMap<>();
    int pageSegMode = DEFAULT_PAGE_SEG_MODE;
    if (rawArguments instanceof Map) {
      for (Map.Entry<?, ?> entry : ((Map<?, ?>) rawArguments).entrySet()) {
        if (!(entry.getKey() instanceof String) || !(entry.getValue() instanceof String)) {
          throw new IllegalArgumentException("OCR args must contain string keys and values.");
        }
        final String name = (String) entry.getKey();
        final String value = (String) entry.getValue();
        if ("psm".equals(name)) {
          try {
            pageSegMode = Integer.parseInt(value);
          } catch (NumberFormatException error) {
            throw new IllegalArgumentException("OCR psm must be an integer.", error);
          }
          if (pageSegMode < 0 || pageSegMode > 13) {
            throw new IllegalArgumentException("OCR psm must be between 0 and 13.");
          }
        } else {
          variables.put(name, value);
        }
      }
    }

    return new OcrNativeWorker.Request(
        imagePath,
        dataPath,
        language,
        Collections.unmodifiableMap(variables),
        pageSegMode,
        "extractHocr".equals(call.method));
  }

  private static String requiredString(MethodCall call, String name) {
    final String value = optionalString(call, name);
    if (value == null || value.trim().isEmpty()) {
      throw new IllegalArgumentException("OCR argument '" + name + "' is required.");
    }
    return value;
  }

  private static String optionalString(MethodCall call, String name) {
    final Object value = call.argument(name);
    if (value == null) return null;
    if (!(value instanceof String)) {
      throw new IllegalArgumentException("OCR argument '" + name + "' must be a string.");
    }
    return (String) value;
  }

  private static OcrNativeWorker createWorker() {
    final TesseractSession session = new TesseractSession(
        new TesseractSession.ApiFactory() {
          @Override
          public TesseractSession.NativeApi create() {
            return new TessBaseApiAdapter();
          }
        });
    return new OcrNativeWorker(
        session,
        new OcrNativeWorker.CallbackDispatcher() {
          @Override
          public void dispatch(Runnable callback) {
            if (!MAIN_HANDLER.post(callback)) {
              Log.w(TAG, "Main thread rejected an OCR result callback.");
            }
          }
        },
        new OcrNativeWorker.ErrorReporter() {
          @Override
          public void report(String message, Throwable error) {
            Log.e(TAG, message, error);
          }
        });
  }

  private static final class TessBaseApiAdapter implements TesseractSession.NativeApi {
    private final TessBaseAPI api = new TessBaseAPI();
    private String language = "unknown";
    private boolean recycled;

    @Override
    public boolean init(String dataPath, String requestedLanguage) {
      language = requestedLanguage;
      return api.init(dataPath, requestedLanguage);
    }

    @Override
    public void setVariable(String name, String value) {
      api.setVariable(name, value);
    }

    @Override
    public void setPageSegMode(int mode) {
      api.setPageSegMode(mode);
    }

    @Override
    public void setImage(File imageFile) {
      api.setImage(imageFile);
    }

    @Override
    public String getUtf8Text() {
      return api.getUTF8Text();
    }

    @Override
    public String getHocrText(int pageNumber) {
      return api.getHOCRText(pageNumber);
    }

    @Override
    public void stop() {
      api.stop();
    }

    @Override
    public void recycle() {
      if (recycled) return;
      api.recycle();
      recycled = true;
      Log.i(TAG, "Recycled TessBaseAPI for language=" + language);
    }
  }
}
