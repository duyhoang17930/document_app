package android.print;

/**
 * Android exposes the callback types but keeps their constructors package
 * private. Keep this small bridge in their package so our private WebView
 * renderer can receive layout/write completion without a system print dialog.
 */
public final class WordPdfCallbacks {
    private WordPdfCallbacks() {}

    public abstract static class Layout extends PrintDocumentAdapter.LayoutResultCallback {
        public Layout() { super(); }
    }

    public abstract static class Write extends PrintDocumentAdapter.WriteResultCallback {
        public Write() { super(); }
    }
}
