const {ImageKit, toFile} = require("@imagekit/nodejs")

const ImageKitClient = new ImageKit({
    privateKey: process.env.IMAGEKIT_PRIVATE_KEY,
})

async function uploadFile(file, mimeType){
    const fileName = "music_" + Date.now()
    const uploadableFile = await toFile(file, fileName, {type: mimeType})

    const result = await ImageKitClient.files.upload({
        file: uploadableFile,
        fileName,
        folder: "SPOTIFY-BACKEND/music"
    })

    return result;

}

module.exports = {uploadFile};