# Soundwave API

The Express/MongoDB backend is separate from the Flutter and web frontends.

From this directory, install dependencies and start the API:

```powershell
npm install
npm start
```

The API listens on port `3000` by default. Set `PORT` to change it. Configure
the existing database, JWT, and media-storage environment variables in
`backend\.env`. For a separately hosted browser frontend, set
`FRONTEND_ORIGINS` to its exact origin (comma-separated for multiple origins).
In development, the Flutter web server origins `http://localhost:8090`,
`http://127.0.0.1:8090` and website origins `http://localhost:3100`,
`http://127.0.0.1:3100` are allowed by default. Production requires explicitly
configuring `FRONTEND_ORIGINS`.
Native Flutter clients authenticate with the bearer token returned by the
login/register endpoints.
