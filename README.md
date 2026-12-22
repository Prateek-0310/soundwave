# Soundwave

Soundwave is a music project with separate web, Flutter, and Express frontends.

## Project layout

- `backend/` — Express API, MongoDB models, authentication, and media uploads.
- `frontend/web/` — website and installable web app.
- `frontend/mobile/` — Flutter app for Android, iOS, and web.

## Run locally

Start the API from the backend directory:

```powershell
cd backend
npm install
npm start
```

Run the Flutter app:

```powershell
cd frontend\mobile
flutter pub get
flutter run
```

The API requires the MongoDB, JWT, and media-storage environment variables
documented in [backend/README.md](backend/README.md). Configure the Flutter API
address and website hosting details in [frontend/README.md](frontend/README.md).
