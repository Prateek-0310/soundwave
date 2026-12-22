const musicModel = require("../models/music.model");
const albumModel = require("../models/album.model")
const userModel = require("../models/user.model");
const {uploadFile} = require("../services/storage.service")
const jwt = require("jsonwebtoken");




async function createMusic(req,res){

    const token = req.cookies.token;

    if(!token){
        return res.status(401).json({ message: "Unauthorized"})
    }

    let decoded;
    try{
        decoded = jwt.verify(token,process.env.JWT_SECRET)
    }catch(err){
        return res.status(401).json({message: "Unauthorized"})
    }

    if(!decoded || typeof decoded !== "object" || !decoded.id){
        return res.status(401).json({message: "Unauthorized"})
    }

    let user;
    try{
        user = await userModel.findById(decoded.id)
    }catch(err){
        console.error("Music upload user lookup failed:", err);
        return res.status(500).json({message: "Failed to verify upload permissions"})
    }

    if(!user){
        return res.status(401).json({message: "Unauthorized"})
    }

    if(user.role !== "artist"){
        return res.status(403).json({message: "Only artists can upload music"})
    }

    const {title} = req.body;
    const file = req.files?.[0];

    if(!title || !file){
        return res.status(400).json({message: "Title and audio file are required"})
    }

    let result;
    try {
        result = await uploadFile(file.buffer, file.mimetype)
    } catch (err) {
        console.error("ImageKit music upload failed:", err);
        return res.status(502).json({
            message: "Music storage upload failed",
            ...(process.env.NODE_ENV !== "production" && {
                error: err instanceof Error ? err.message : String(err),
            }),
        })
    }

    let music;
    try {
        music = await musicModel.create({
            uri: result.url,
            title,
            artist: req.user.id,

        })
    } catch (err) {
        console.error("Music database save failed:", err);
        return res.status(500).json({
            message: "Music record save failed",
            ...(process.env.NODE_ENV !== "production" && {
                error: err instanceof Error ? err.message : String(err),
            }),
        })
    }

    res.status(201).json({
        message: "Music uploaded successfully",
        music:{
            id: music._id,
            uri: music.uri,
            title: music.title,
            artist: music.artist,
        }
    })
}

async function createAlbum(req,res) {
    const token = req.cookies.token;

    if(!token){
       return res.status(401).json({message: "Unauthorized"})
    }

    try{
        const decoded = jwt.verify(token, process.env.JWT_SECRET)

        if(decoded.role !== "artist"){
            return res.status(403).json({message: "You don't have access to create an album"})
        }

        const {title, musicIds} = req.body;

        const album = await albumModel.create({
            title,
            artist: decoded.id,
            musics: musicIds,
        })

        res.status(201).json({
            message: "Album created successfully",
            album: {
                id: album._id,
                title: album.title,
                artist: album.artist,
                music: album.music,
            }
        })
    } catch (err) {
        if (err instanceof jwt.JsonWebTokenError) {
            return res.status(401).json({message: "Unauthorized"})
        }

        console.error("Album creation failed:", err);
        return res.status(500).json({message: "Album creation failed"})
    }
}

async function getAllMusics(req,res){

    const musics = await musicModel.find().populate("artist","username email")

    res.status(200).json({
        message: "Musics fetched successfully",
        musics: musics,
    })
}

async function getAllAlbums(req, res){
    const albums = await albumModel.find().populate("artist","username email").populate("musics")
    res.status(200).json({
        message: "Albums fetched successfully",
        albums: albums,

    })
}

module.exports = {createMusic, createAlbum, getAllMusics, getAllAlbums}