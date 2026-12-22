const express = require('express');
const cookieParser= require('cookie-parser');
const cors = require('cors');
const authRoutes = require('./routes/auth.routes');
const musicRoutes = require('./routes/music.routes');



const app = express();
app.use(express.json());
app.use(cookieParser());

const configuredOrigins = (process.env.FRONTEND_ORIGINS || '')
    .split(',')
    .map((origin) => origin.trim())
    .filter(Boolean);
const developmentOrigins = [
    'http://localhost:8090',
    'http://127.0.0.1:8090',
    'http://localhost:3100',
    'http://127.0.0.1:3100',
];
const allowedOrigins = configuredOrigins.length
    ? configuredOrigins
    : process.env.NODE_ENV === 'production'
        ? []
        : developmentOrigins;

app.use(cors({
    origin: allowedOrigins.length ? allowedOrigins : false,
    allowedHeaders: ['Content-Type', 'Authorization'],
}));

app.use('/api/auth', authRoutes);
app.use('/api/music', musicRoutes);


module.exports = app;