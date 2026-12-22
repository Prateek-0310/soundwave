# Soundwave frontends

The frontends are independent of the Express API:

- `mobile/` is the Flutter Android/iOS app.
- `web/public/` is the existing browser frontend and installable PWA.

## Flutter app

Install Flutter dependencies and start the app:

```powershell
cd frontend\mobile
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:3000
```

The default API URL is `http://10.0.2.2:3000` for the Android emulator and
`http://localhost:3000` for iOS Simulator. For a physical phone, set
`API_BASE_URL` to the development computer's LAN address. Use an HTTPS API URL
for production.

## Website

Serve `web\public` from a static web server. `config.js` uses the same-origin
API by default; to host the website separately, set `SOUNDWAVE_API_URL` in
`web\public\config.js` to the backend origin and configure that website's origin
in the backend's `FRONTEND_ORIGINS` environment variable.
