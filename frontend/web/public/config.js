const isLocalSoundwaveHost = ["localhost", "127.0.0.1"].includes(window.location.hostname);
window.SOUNDWAVE_API_URL = isLocalSoundwaveHost
  ? `${window.location.protocol}//${window.location.hostname}:3000`
  : "";
