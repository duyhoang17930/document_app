# Privacy and data flow

Core document editing, scans, OCR and Office-to-PDF conversion run locally.
Files leave the device only when the user explicitly shares, exports, prints,
or uploads them. No app-owned backend, advertising or tracking is used.

| Operation | Network | Data retained |
| --- | --- | --- |
| Local open/edit/save | No | App-owned copy and draft journal |
| Office to PDF | No | Local PDF output |
| OCR | No | Bundled English/Vietnamese models; temporary images removed after recognition |
| Cloud browse/import | User connects Google Drive or Dropbox | Provider OAuth authorization; downloaded copy in local library |
| Cloud upload | User selects a file and upload destination | New file in the selected provider; existing remote files are not overwritten |
| Share/print/export | Selected system destination may use network | Controlled by the selected recipient/provider |

Google access is mediated by its sign-in SDK. Dropbox uses PKCE and verifies
OAuth callback state; refresh tokens are stored with flutter_secure_storage.
Disconnect removes the provider connection. Imports already saved locally remain.
Cloud requests use HTTPS and limit transfers to 50 MB. Document content and
OAuth tokens are not logged by the connector.

## Build configuration

Cloud buttons remain unavailable until the owner supplies provider registration.
Use Dart defines GOOGLE_WEB_CLIENT_ID, GOOGLE_IOS_CLIENT_ID and DROPBOX_APP_KEY.
Register Dropbox redirect URI `documentapp-oauth://callback`. Enable Drive API
and register Android package/certificate and iOS bundle ID with Google. On iOS,
also set the Xcode build setting GOOGLE_REVERSED_CLIENT_ID to the reversed iOS
client ID: Info.plist uses it for the native callback scheme. A Dart define alone
does not configure that native scheme. No credentials are embedded in this repo.
APP_STORE_URL enables Rate App; APP_PUBLIC_URL (or APP_STORE_URL as fallback)
enables Share App. These must be real owner-supplied URLs.

Provider login and native share/print/scanner/OCR require Android/iOS device
verification. Android release signing and application ID setup are outside this
change. The hosted privacy policy should reflect optional cloud transfers before
shipping a cloud-enabled build.
