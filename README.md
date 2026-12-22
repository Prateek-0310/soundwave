# Soundwave

Soundwave is a Spotify-inspired music app with a Flutter client, a standalone
website/PWA, and a separate Express API.

## Features

- User registration and login with JWT authentication.
- Browse, search, and play tracks and albums.
- Save liked songs on the device.
- Upload music and create albums through artist-only API routes.
- Responsive website with installable PWA support.
- Native Flutter apps for Android and iOS, plus Flutter web.

## Project structure

```text
backend/
  src/
    controllers/       API request handlers
    db/                MongoDB connection
    middlewares/       JWT authorization
    models/            Mongoose models
    routes/            Auth and music endpoints
    services/          ImageKit media uploads
frontend/
  mobile/              Flutter Android, iOS, and web app
  web/public/          Standalone website and PWA
```

## Requirements

- Node.js 18 or newer and npm.
- Flutter SDK (stable) and Dart.
- A reachable MongoDB database.
- An ImageKit private key for music uploads.

## Configure and run the backend

Create `backend/.env` with your own credentials:

```dotenv
MONGO_URI=your-mongodb-connection-string
JWT_SECRET=replace-with-a-long-random-secret
IMAGEKIT_PRIVATE_KEY=your-imagekit-private-key
PORT=3000
```

Never commit `.env` files or put credentials in frontend code. Start the API
from the repository root:

```powershell
cd backend
npm install
npm start
```

The API listens on `http://localhost:3000` by default. MongoDB must be
reachable when the API starts. The website and mobile app are hosted separately
and call this API.

### API routes

| Method | Path | Access | Description |
| --- | --- | --- | --- |
| `POST` | `/api/auth/register` | Public | Register a user |
| `POST` | `/api/auth/login` | Public | Log in and receive a JWT |
| `GET` | `/api/music/` | User | List tracks |
| `GET` | `/api/music/albums` | User | List albums and their tracks |
| `POST` | `/api/music/upload` | Artist | Upload a track |
| `POST` | `/api/music/album` | Artist | Create an album |

Send the JWT in an `Authorization: Bearer <token>` header for authenticated
requests. Artist-only routes require an artist account.

## Run the Flutter app

From a second terminal:

```powershell
cd frontend\mobile
flutter pub get
flutter run
```

The default API address is:

- Android emulator: `http://10.0.2.2:3000`
- iOS Simulator: `http://localhost:3000`
- Flutter web: `http://localhost:3000`

For a physical device, use the development computer's LAN address:

```powershell
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000
```

Replace the example address with your computer's address. For production and
release builds, use an HTTPS API URL:

```powershell
flutter build apk --release --dart-define=API_BASE_URL=https://api.example.com
flutter build web --release --dart-define=API_BASE_URL=https://api.example.com
```

Run the Flutter checks with:

```powershell
flutter analyze
flutter test
```

## Run the standalone website

Serve `frontend/web/public` with a static web server. For example:

```powershell
cd frontend\web\public
npx --yes http-server . -p 3100
```

Open `http://localhost:3100`. On local development hosts, `config.js`
automatically points the website to the API on port `3000`. To use a different
API address, set `window.SOUNDWAVE_API_URL` in `config.js`.

To host the website on a different origin, set `FRONTEND_ORIGINS` in the
backend environment to the exact website origin. Separate origins also require
HTTPS in production. The website can be installed from a browser that supports
PWA installation.

## More setup notes

- [Backend setup and CORS](backend/README.md)
- [Frontend setup and API URLs](frontend/README.md)
- [Flutter app setup](frontend/mobile/README.md)
