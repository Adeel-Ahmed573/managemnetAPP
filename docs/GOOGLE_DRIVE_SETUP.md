# Google Drive Backup Setup (Android)

Local SQLite backups, sharing, folder saving, and CSV exports work **100% offline** out of the box.

To also upload and restore backups from Google Drive's private `appDataFolder`, complete these steps once in Google Cloud Console:

1. **Create / open a Google Cloud Project** at <https://console.cloud.google.com/> and enable the **Google Drive API**.
2. **Configure OAuth Consent Screen** (External or Internal) and add your Google account as a test user (or publish the app) with scope `https://www.googleapis.com/auth/drive.appdata`.
3. **Create an Android OAuth 2.0 Client ID**:
   - **Package name:** `com.pubgmanager.app`
   - **SHA-1 certificate fingerprint:** run in `android/`:
     ```powershell
     .\gradlew signingReport
     ```
     and copy the SHA-1 for your debug or release keystore.
4. Open **Backup & Restore** in the app drawer and tap **Sign in to Google Drive**.
