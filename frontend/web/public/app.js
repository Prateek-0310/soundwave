(() => {
  const state = {
    user: null,
    tracks: [],
    albums: [],
    favorites: new Set(readFavorites()),
    currentIndex: -1,
    view: "home",
    libraryTab: "all",
    searchFilter: "all",
    toastTimer: null,
    repeat: false,
    shuffle: false,
  };

  const $ = (selector, root = document) => root.querySelector(selector);
  const audio = $("#audio-player");
  const apiBaseUrl = String(window.SOUNDWAVE_API_URL || "").replace(/\/+$/, "");
  const tokenStorageKey = "soundwave:access-token";
  const escapeHtml = (value) => String(value ?? "").replace(/[&<>"']/g, (character) => ({
    "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;",
  })[character]);
  const idOf = (item) => item?._id || item?.id || "";
  const artistOf = (track) => typeof track?.artist === "object" ? track.artist?.username || "Unknown artist" : "Unknown artist";
  const icon = (name) => `<svg><use href="#icon-${name}"/></svg>`;

  function readFavorites() {
    try {
      const saved = JSON.parse(localStorage.getItem("soundwave:favorites") || "[]");
      return Array.isArray(saved) ? saved : [];
    } catch {
      return [];
    }
  }

  function showToast(message) {
    const toast = $("#toast");
    toast.textContent = message;
    toast.classList.add("is-visible");
    window.clearTimeout(state.toastTimer);
    state.toastTimer = window.setTimeout(() => toast.classList.remove("is-visible"), 2700);
  }

  function setAuthMode(mode) {
    const registering = mode === "register";
    $("#auth-title").textContent = registering ? "Make yourself at home." : "Come on in.";
    $("#auth-subtitle").textContent = registering ? "Your music, your space, your kind of sound." : "A good soundtrack starts with you.";
    $("#username-field").hidden = !registering;
    $("#auth-username").required = registering;
    $("#auth-password").autocomplete = registering ? "new-password" : "current-password";
    $("#auth-submit").innerHTML = registering ? "Create account <span>→</span>" : "Log in <span>→</span>";
    $("#auth-switch-text").textContent = registering ? "Already have an account?" : "New around here?";
    $("#auth-switch-button").textContent = registering ? "Log in" : "Create an account";
    $("#auth-form").dataset.mode = mode;
    $("#auth-error").textContent = "";
  }

  function openAuth(mode = "login") {
    setAuthMode(mode);
    $("#auth-modal").hidden = false;
    window.setTimeout(() => $(mode === "register" ? "#auth-username" : "#auth-email").focus(), 40);
  }

  function closeAuth() {
    $("#auth-modal").hidden = true;
  }

  async function request(url, options = {}) {
    const accessToken = localStorage.getItem(tokenStorageKey);
    const response = await fetch(`${apiBaseUrl}${url}`, {
      credentials: apiBaseUrl ? "omit" : "same-origin",
      ...options,
      headers: {
        "Content-Type": "application/json",
        ...options.headers,
        ...(accessToken ? { Authorization: `Bearer ${accessToken}` } : {}),
      },
    });
    const body = await response.json().catch(() => ({}));
    if (!response.ok) {
      const error = new Error(body.message || `Something went wrong (${response.status}).`);
      error.status = response.status;
      throw error;
    }
    return body;
  }

  async function loadCatalog() {
    const [musicResult, albumResult] = await Promise.all([
      request("/api/music/"),
      request("/api/music/albums"),
    ]);
    state.tracks = Array.isArray(musicResult.musics) ? musicResult.musics : [];
    state.albums = Array.isArray(albumResult.albums) ? albumResult.albums : [];
    render();
  }

  function authErrorMessage(error) {
    if (error instanceof TypeError) return "Could not reach Soundwave. Check that the server is running and try again.";
    return error.message;
  }

  function formatTime(seconds) {
    if (!Number.isFinite(seconds) || seconds < 0) return "0:00";
    const minutes = Math.floor(seconds / 60);
    const remainder = Math.floor(seconds % 60).toString().padStart(2, "0");
    return `${minutes}:${remainder}`;
  }

  function tracksForAlbum(album) {
    return (Array.isArray(album?.musics) ? album.musics : []).filter((track) => track && typeof track === "object");
  }

  function coverMarkup(track, extraClass = "") {
    const artwork = track?.cover || track?.image || track?.artwork;
    return `<span class="track-cover ${extraClass}">${artwork ? `<img src="${escapeHtml(artwork)}" alt="" loading="lazy">` : icon("music")}</span>`;
  }

  function renderTrackTable(tracks, emptyMessage = "Nothing to show here yet.") {
    if (!tracks.length) return `<div class="empty-result">${escapeHtml(emptyMessage)}</div>`;
    return `<table class="track-table">
      <thead><tr><th>#</th><th>Title</th><th>Album</th><th></th><th>${icon("clock")}</th></tr></thead>
      <tbody>${tracks.map((track, index) => {
        const id = idOf(track);
        const playing = id && id === idOf(state.tracks[state.currentIndex]);
        const parentAlbum = state.albums.find((album) => tracksForAlbum(album).some((song) => idOf(song) === id));
        return `<tr class="track-row${playing && !audio.paused ? " is-playing" : ""}" data-track-id="${escapeHtml(id)}" tabindex="0" role="button" aria-label="Play ${escapeHtml(track.title || "untitled track")}">
          <td class="track-index"><span class="track-number">${index + 1}</span><span class="row-play">${icon(playing && !audio.paused ? "pause" : "play")}</span></td>
          <td><div class="track-name-cell">${coverMarkup(track)}<span class="track-name"><span class="track-title">${escapeHtml(track.title || "Untitled track")}</span><span class="track-artist">${escapeHtml(artistOf(track))}</span></span></div></td>
          <td>${escapeHtml(parentAlbum?.title || "Single")}</td>
          <td><button class="icon-button track-heart${state.favorites.has(id) ? " is-favorite" : ""}" data-favorite-id="${escapeHtml(id)}" aria-label="${state.favorites.has(id) ? "Remove from" : "Add to"} favorites">${icon("heart")}</button></td>
          <td class="track-duration">${Number.isFinite(track.duration) ? formatTime(track.duration) : "—"}</td>
        </tr>`;
      }).join("")}</tbody>
    </table>`;
  }

  function renderAlbums(albums) {
    if (!albums.length) return `<div class="empty-result">No albums yet. Your music will find its way here.</div>`;
    return `<div class="album-grid">${albums.map((album) => {
      const songs = tracksForAlbum(album);
      const artist = typeof album.artist === "object" ? album.artist?.username || "Unknown artist" : "Soundwave artist";
      return `<button class="album-card" data-album-id="${escapeHtml(idOf(album))}" aria-label="Open ${escapeHtml(album.title)}">
        <span class="album-cover"><span>${icon("music")}</span></span>
        <span class="album-play">${icon("play")}</span>
        <strong>${escapeHtml(album.title || "Untitled album")}</strong>
        <small>${escapeHtml(artist)} · ${songs.length} ${songs.length === 1 ? "song" : "songs"}</small>
      </button>`;
    }).join("")}</div>`;
  }

  function renderSidebar() {
    const favorites = state.tracks.filter((track) => state.favorites.has(idOf(track)));
    const albums = state.albums.slice(0, 5);
    const items = [
      ...(favorites.length ? [{ id: "liked", title: "Liked songs", subtitle: `${favorites.length} saved songs`, type: "favorites" }] : []),
      ...albums.map((album) => ({ id: idOf(album), title: album.title, subtitle: "Album", type: "album" })),
    ];
    $("#sidebar-library").innerHTML = items.length ? items.map((item) => `
      <button class="sidebar-library-item" data-sidebar-type="${item.type}" data-sidebar-id="${escapeHtml(item.id)}">
        <span class="cover-art album-cover">${item.type === "favorites" ? icon("heart") : icon("music")}</span>
        <span><strong>${escapeHtml(item.title)}</strong><small>${escapeHtml(item.subtitle)}</small></span>
      </button>`).join("") : `<div class="sidebar-empty"><span class="sidebar-empty-icon">${icon("music")}</span><span>${state.user ? "Your music will show up here" : "Sign in to see your music"}</span></div>`;
  }

  function renderCatalog() {
    const container = $("#catalog-content");
    const heading = $("#catalog-title");
    const eyebrow = $("#catalog-eyebrow");
    const meta = $("#catalog-meta");
    if (!state.user) {
      heading.textContent = "Your music, all here";
      eyebrow.textContent = "THE GOOD STUFF";
      meta.textContent = "Your library, at a glance";
      container.innerHTML = `<div class="empty-state">
        <span class="empty-art">${icon("music")}<span class="empty-art-star">✳</span></span>
        <h3>There’s room for a favorite.</h3>
        <p>Log in and your songs and albums will show up here. Your next repeat-worthy track is waiting.</p>
        <button class="button button-outline" data-open-auth>Explore your music</button>
      </div>`;
      return;
    }

    if (state.view === "search") {
      heading.textContent = "Find your sound";
      eyebrow.textContent = "SEARCH";
      meta.textContent = "";
      const query = $("#search-input").value.trim().toLowerCase();
      const filteredTracks = state.tracks.filter((track) => `${track.title || ""} ${artistOf(track)}`.toLowerCase().includes(query));
      const filteredAlbums = state.albums.filter((album) => `${album.title || ""} ${typeof album.artist === "object" ? album.artist.username || "" : ""}`.toLowerCase().includes(query));
      const tracks = state.searchFilter === "albums" ? [] : filteredTracks;
      const albums = state.searchFilter === "songs" ? [] : filteredAlbums;
      container.innerHTML = `<div class="filter-row">
        ${["all", "songs", "albums"].map((filter) => `<button class="filter-pill${state.searchFilter === filter ? " is-active" : ""}" data-search-filter="${filter}">${filter[0].toUpperCase()}${filter.slice(1)}</button>`).join("")}
      </div>
      ${query ? `<p class="search-prompt">${tracks.length + albums.length ? `Results for “${escapeHtml(query)}”` : `No matches for “${escapeHtml(query)}”`}</p>` : `<p class="search-prompt">Search your songs and albums to find the right sound.</p>`}
      ${albums.length ? `<h3 class="eyebrow muted-eyebrow" style="margin:17px 0 11px">ALBUMS</h3>${renderAlbums(albums)}` : ""}
      ${tracks.length ? `<h3 class="eyebrow muted-eyebrow" style="margin:21px 0 9px">SONGS</h3>${renderTrackTable(tracks, "No songs match this search.")}` : ""}
      ${query && !tracks.length && !albums.length ? `<div class="empty-result">Try another title or artist.</div>` : ""}`;
      return;
    }

    if (state.view === "library") {
      const activeTab = state.libraryTab;
      const favorites = state.tracks.filter((track) => state.favorites.has(idOf(track)));
      heading.textContent = "Your library";
      eyebrow.textContent = "YOUR COLLECTION";
      meta.textContent = `${state.tracks.length} songs · ${state.albums.length} albums`;
      container.innerHTML = `<div class="library-tabs">
        ${["all", "songs", "albums", "favorites"].map((tab) => `<button class="library-tab${activeTab === tab ? " is-active" : ""}" data-library-tab="${tab}">${tab === "all" ? "All" : tab === "favorites" ? "Liked songs" : tab[0].toUpperCase() + tab.slice(1)}</button>`).join("")}
      </div>
      ${activeTab === "albums" ? renderAlbums(state.albums) : ""}
      ${activeTab === "all" || activeTab === "songs" ? renderTrackTable(state.tracks, "No songs have been added yet.") : ""}
      ${activeTab === "favorites" ? renderTrackTable(favorites, "Save a song with the heart button and it’ll be here.") : ""}`;
      return;
    }

    if (state.view === "album") {
      const album = state.albums.find((item) => idOf(item) === state.activeAlbumId);
      if (!album) { state.view = "library"; renderCatalog(); return; }
      const songs = tracksForAlbum(album);
      const artist = typeof album.artist === "object" ? album.artist?.username || "Unknown artist" : "Soundwave artist";
      heading.textContent = album.title || "Album";
      eyebrow.textContent = "ALBUM";
      meta.textContent = "";
      container.innerHTML = `<button class="back-link" data-view="library">${icon("chevron-left")} Back to your library</button>
      <div class="album-detail-heading"><span class="album-detail-cover">${icon("music")}</span><div class="album-detail-copy"><span class="eyebrow muted-eyebrow">ALBUM</span><h3>${escapeHtml(album.title || "Untitled album")}</h3><p>${escapeHtml(artist)} · ${songs.length} ${songs.length === 1 ? "song" : "songs"}</p></div></div>
      <button class="button button-accent" id="play-album">${icon("play")} Play album</button>
      <div style="margin-top:19px">${renderTrackTable(songs, "This album doesn’t have any songs yet.")}</div>`;
      return;
    }

    heading.textContent = "Made for your ears";
    eyebrow.textContent = "THE GOOD STUFF";
    meta.textContent = `${state.tracks.length} songs · ${state.albums.length} albums`;
    container.innerHTML = state.tracks.length
      ? renderTrackTable(state.tracks.slice(0, 8), "No songs have been added yet.")
      : `<div class="empty-state"><span class="empty-art">${icon("music")}<span class="empty-art-star">✳</span></span><h3>Your playlist is a blank canvas.</h3><p>There aren’t any tracks yet. Check back when music has been added to your collection.</p></div>`;
  }

  function render() {
    $("#user-greeting").hidden = !state.user;
    $("#user-greeting").textContent = state.user ? `Hey, ${state.user.username}` : "";
    $("#login-button").hidden = Boolean(state.user);
    $("#signup-button").hidden = Boolean(state.user);
    $("#hero-description").textContent = state.user
      ? "Your library is right here. Pick a song, settle in, and let the rest of the day wait."
      : "The music you love, all in one place. Sign in to explore your collection and press play on something good.";
    $("#hero-cta").innerHTML = state.user ? `Browse your music ${icon("play")}` : `Start listening ${icon("play")}`;
    $("#hero-cta").dataset.view = state.user ? "library" : "";
    $("#quick-picks-title").textContent = state.user ? "Your soundtrack, in a few good places" : "A little something to start";
    $("#quick-picks-section").hidden = state.view === "search" || state.view === "album";
    $("#catalog-section").hidden = state.view === "home" && !state.user && false;
    $("#search-box").classList.toggle("is-searching", state.view === "search");
    document.querySelectorAll(".nav-link").forEach((button) => button.classList.toggle("is-active", button.dataset.view === (state.view === "album" ? "library" : state.view)));
    renderSidebar();
    renderCatalog();
    renderNowPlaying();
  }

  function renderNowPlaying() {
    const current = state.tracks[state.currentIndex];
    $("#now-title").textContent = current?.title || "Pick something you love";
    $("#now-artist").textContent = current ? artistOf(current) : "Your next favorite could be here";
    $("#now-art").innerHTML = current ? coverMarkup(current) : icon("music");
    const favoriteButton = $("#now-favorite");
    favoriteButton.hidden = !current;
    favoriteButton.classList.toggle("is-favorite", Boolean(current && state.favorites.has(idOf(current))));
    favoriteButton.setAttribute("aria-label", current && state.favorites.has(idOf(current)) ? "Remove from favorites" : "Add to favorites");
    $("#player-toggle").innerHTML = icon(audio.paused ? "play" : "pause");
    $("#player-toggle").setAttribute("aria-label", audio.paused ? "Play" : "Pause");
    $("#current-time").textContent = formatTime(audio.currentTime);
    $("#duration").textContent = formatTime(audio.duration);
    $("#progress").value = audio.duration ? Math.round(audio.currentTime / audio.duration * 100) : 0;
  }

  async function playTrack(track) {
    const index = state.tracks.findIndex((item) => idOf(item) === idOf(track));
    if (index < 0) return;
    state.currentIndex = index;
    if (!track.uri) {
      renderNowPlaying();
      showToast("This track doesn’t have an audio file yet.");
      return;
    }
    if (audio.src !== track.uri) audio.src = track.uri;
    try {
      await audio.play();
      render();
    } catch (error) {
      render();
      showToast(error?.name === "NotAllowedError" ? "Press play to start listening." : "This track couldn’t be played. Check its audio file and try again.");
    }
  }

  function playAlbum(album) {
    const tracks = tracksForAlbum(album);
    if (!tracks.length) {
      showToast("This album doesn’t have any songs yet.");
      return;
    }
    playTrack(tracks[0]);
  }

  function changeTrack(direction) {
    if (!state.tracks.length) {
      showToast("Sign in and add some music to get started.");
      return;
    }
    if (state.currentIndex < 0) {
      playTrack(state.tracks[direction < 0 ? state.tracks.length - 1 : 0]);
      return;
    }
    const nextIndex = state.shuffle
      ? Math.floor(Math.random() * state.tracks.length)
      : (state.currentIndex + direction + state.tracks.length) % state.tracks.length;
    playTrack(state.tracks[nextIndex]);
  }

  function saveFavorites() {
    try {
      localStorage.setItem("soundwave:favorites", JSON.stringify([...state.favorites]));
    } catch {
      showToast("Favorites couldn’t be saved in this browser.");
    }
  }

  function toggleFavorite(track) {
    const id = idOf(track);
    if (!id) return;
    if (state.favorites.has(id)) state.favorites.delete(id);
    else state.favorites.add(id);
    saveFavorites();
    render();
  }

  function setView(view) {
    state.view = view;
    if (view === "search") state.searchFilter = "all";
    if (view === "library") state.libraryTab = "all";
    $("#content-scroll").scrollTo({ top: 0, behavior: "smooth" });
    render();
    if (view === "search") $("#search-input").focus();
  }

  async function submitAuth(event) {
    event.preventDefault();
    const form = event.currentTarget;
    const mode = form.dataset.mode;
    const submit = $("#auth-submit");
    const errorBox = $("#auth-error");
    errorBox.textContent = "";
    submit.disabled = true;
    submit.textContent = mode === "register" ? "Creating account…" : "Logging in…";
    const body = {
      email: $("#auth-email").value.trim(),
      password: $("#auth-password").value,
    };
    if (mode === "register") body.username = $("#auth-username").value.trim();
    try {
      const result = await request(`/api/auth/${mode}`, { method: "POST", body: JSON.stringify(body) });
      if (result.token) localStorage.setItem(tokenStorageKey, result.token);
      state.user = result.user || { username: body.username || body.email.split("@")[0] };
      closeAuth();
      $("#auth-form").reset();
      setView("home");
      try {
        await loadCatalog();
        showToast(`Welcome to Soundwave, ${state.user.username}.`);
      } catch (error) {
        showToast(`You’re signed in, but your music couldn’t load: ${authErrorMessage(error)}`);
      }
    } catch (error) {
      errorBox.textContent = authErrorMessage(error);
    } finally {
      submit.disabled = false;
      submit.innerHTML = mode === "register" ? "Create account <span>→</span>" : "Log in <span>→</span>";
    }
  }

  async function restoreSession() {
    try {
      const result = await request("/api/music/");
      state.user = { username: "there" };
      state.tracks = Array.isArray(result.musics) ? result.musics : [];
      const albums = await request("/api/music/albums");
      state.albums = Array.isArray(albums.albums) ? albums.albums : [];
    } catch (error) {
      if (error.status === 401 || error.status === 403) {
        localStorage.removeItem(tokenStorageKey);
      }
      state.user = null;
      state.tracks = [];
      state.albums = [];
    }
    render();
  }

  document.addEventListener("click", (event) => {
    const viewButton = event.target.closest("[data-view]");
    if (viewButton?.dataset.view) { setView(viewButton.dataset.view); return; }
    if (event.target.closest("[data-open-auth]")) { openAuth("login"); return; }
    if (event.target.closest("#login-button")) { openAuth("login"); return; }
    if (event.target.closest("#signup-button")) { openAuth("register"); return; }
    if (event.target.closest("#hero-cta")) {
      if (!state.user) openAuth("login");
      return;
    }
    if (event.target.closest("#modal-close")) { closeAuth(); return; }
    if (event.target.closest("#auth-switch-button")) {
      setAuthMode($("#auth-form").dataset.mode === "register" ? "login" : "register");
      return;
    }

    const filterButton = event.target.closest("[data-search-filter]");
    if (filterButton) { state.searchFilter = filterButton.dataset.searchFilter; renderCatalog(); return; }
    const tabButton = event.target.closest("[data-library-tab]");
    if (tabButton) { state.libraryTab = tabButton.dataset.libraryTab; renderCatalog(); return; }

    const sidebarButton = event.target.closest("[data-sidebar-type]");
    if (sidebarButton?.dataset.sidebarType === "favorites") {
      state.libraryTab = "favorites";
      setView("library");
      state.libraryTab = "favorites";
      renderCatalog();
      return;
    }
    if (sidebarButton?.dataset.sidebarType === "album") {
      state.activeAlbumId = sidebarButton.dataset.sidebarId;
      setView("album");
      return;
    }

    const albumCard = event.target.closest("[data-album-id]");
    if (albumCard) { state.activeAlbumId = albumCard.dataset.albumId; setView("album"); return; }
    if (event.target.closest("#play-album")) {
      const album = state.albums.find((item) => idOf(item) === state.activeAlbumId);
      if (album) playAlbum(album);
      return;
    }

    const heartButton = event.target.closest("[data-favorite-id]");
    if (heartButton) {
      const track = state.tracks.find((item) => idOf(item) === heartButton.dataset.favoriteId);
      if (track) toggleFavorite(track);
      return;
    }
    const trackRow = event.target.closest("[data-track-id]");
    if (trackRow) {
      const track = state.tracks.find((item) => idOf(item) === trackRow.dataset.trackId)
        || state.albums.flatMap(tracksForAlbum).find((item) => idOf(item) === trackRow.dataset.trackId);
      if (track) playTrack(track);
      return;
    }
    const quickPick = event.target.closest(".quick-pick");
    if (quickPick) {
      if (!state.user) openAuth("login");
      else if (state.tracks.length) playTrack(state.tracks[Math.floor(Math.random() * state.tracks.length)]);
      else showToast("No songs have been added to your library yet.");
      return;
    }
    if (event.target.closest(".create-playlist")) {
      showToast("Personal playlists are coming soon.");
      return;
    }
    if (event.target.closest("#now-favorite")) {
      const current = state.tracks[state.currentIndex];
      if (current) toggleFavorite(current);
      return;
    }
    if (event.target.closest("#player-toggle")) {
      if (!state.user) { openAuth("login"); return; }
      if (state.currentIndex < 0) { changeTrack(1); return; }
      if (audio.paused) audio.play().catch(() => showToast("This track couldn’t be played. Check its audio file and try again."));
      else audio.pause();
      renderNowPlaying();
      return;
    }
    if (event.target.closest("#previous-button")) { changeTrack(-1); return; }
    if (event.target.closest("#next-button")) { changeTrack(1); return; }
    if (event.target.closest("#shuffle-button")) {
      state.shuffle = !state.shuffle;
      $("#shuffle-button").classList.toggle("is-on", state.shuffle);
      showToast(state.shuffle ? "Shuffle is on." : "Shuffle is off.");
      return;
    }
    if (event.target.closest("#repeat-button")) {
      state.repeat = !state.repeat;
      audio.loop = state.repeat;
      $("#repeat-button").classList.toggle("is-on", state.repeat);
      showToast(state.repeat ? "Repeat is on." : "Repeat is off.");
      return;
    }
    if (event.target.closest("[data-history]")) {
      showToast("You’re right where you need to be.");
    }
  });

  document.addEventListener("keydown", (event) => {
    if (event.key === "Escape" && !$("#auth-modal").hidden) closeAuth();
    if (event.key === "/" && !event.target.matches("input, textarea")) {
      event.preventDefault();
      setView("search");
    }
    if ((event.key === "Enter" || event.key === " ") && event.target.matches(".track-row")) {
      event.preventDefault();
      event.target.click();
    }
  });

  $("#auth-form").addEventListener("submit", submitAuth);
  $("#search-input").addEventListener("input", () => {
    if (state.view !== "search") {
      state.view = "search";
      state.searchFilter = "all";
      $("#quick-picks-section").hidden = true;
      $("#catalog-section").hidden = false;
      document.querySelectorAll(".nav-link").forEach((button) => button.classList.toggle("is-active", button.dataset.view === "search"));
    }
    renderCatalog();
  });
  $("#volume").addEventListener("input", (event) => { audio.volume = Number(event.target.value); });
  $("#progress").addEventListener("input", (event) => {
    if (Number.isFinite(audio.duration) && audio.duration > 0) audio.currentTime = Number(event.target.value) / 100 * audio.duration;
  });
  audio.volume = Number($("#volume").value);
  ["timeupdate", "loadedmetadata", "play", "pause", "ended"].forEach((name) => audio.addEventListener(name, () => {
    if (name === "ended" && !state.repeat) changeTrack(1);
    else renderNowPlaying();
  }));

  render();
  restoreSession();

  let installPrompt;
  const installButton = $("#app-install");
  const isStandalone = window.matchMedia("(display-mode: standalone)").matches || window.navigator.standalone === true;
  const isAppleMobile = /iphone|ipad|ipod/i.test(navigator.userAgent)
    || (navigator.platform === "MacIntel" && navigator.maxTouchPoints > 1);
  installButton.hidden = isStandalone || !isAppleMobile;
  if ("serviceWorker" in navigator) {
    window.addEventListener("load", () => {
      navigator.serviceWorker.register("/sw.js").catch((error) => {
        console.error("Soundwave offline support could not be enabled:", error);
      });
    });
  }
  window.addEventListener("beforeinstallprompt", (event) => {
    event.preventDefault();
    installPrompt = event;
    installButton.hidden = isStandalone;
  });
  installButton.addEventListener("click", async () => {
    if (!installPrompt) {
      showToast(isAppleMobile
        ? "To install, tap Share in Safari, then Add to Home Screen."
        : "Use your browser menu to install Soundwave as an app.");
      return;
    }
    installPrompt.prompt();
    await installPrompt.userChoice;
    installPrompt = null;
    installButton.hidden = true;
  });
  window.addEventListener("appinstalled", () => {
    installPrompt = null;
    installButton.hidden = true;
    showToast("Soundwave is ready on your home screen.");
  });
  window.addEventListener("online", () => showToast("You’re back online."));
  window.addEventListener("offline", () => showToast("You’re offline. Your app shell is still available."));
})();
