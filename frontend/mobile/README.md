# Soundwave mobile app

This is the Flutter Android/iOS client. It uses the separate Express API in
`../../backend`.

Start the backend from the repository root:

```powershell
cd backend
npm install
npm start
```

Then, in a second terminal, run the app:

```powershell
cd frontend\mobile
flutter pub get
flutter run
```

The default API address is `http://10.0.2.2:3000` for the Android emulator and
`http://localhost:3000` for the iOS Simulator. Override it when needed:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000
```

Use the development computer's LAN address for a physical phone, and an HTTPS
API address for production.
