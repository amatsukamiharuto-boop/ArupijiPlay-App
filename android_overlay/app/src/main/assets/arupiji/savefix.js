/*
 * ArupijiPlay - pulihkan daftar slot save.
 *
 * RPG Maker menampilkan slot di layar Load dari berkas "global" (daftar slot), BUKAN dari ada atau
 * tidaknya file fileN. Kalau file save disalin ke folder save tapi berkas global-nya tidak cocok
 * (misalnya tidak ikut disalin), slotnya terlihat kosong walaupun filenya ada.
 *
 * Skrip ini membaca semua fileN di folder save, lalu melengkapi slot yang belum ada di daftar.
 * Slot yang sudah terdaftar tidak disentuh.
 */
(function () {
  'use strict';
  if (window.__arpSaveFix || !window.ArupijiNative) return;
  window.__arpSaveFix = true;

  var N = window.ArupijiNative;
  var prefs = {};
  try { prefs = JSON.parse(N.getPrefs()); } catch (e) {}
  var EN = prefs.appLang === 'en';
  function tt(id, en) { return EN ? en : id; }
  function log(level, msg) { try { N.log(level, '[savefix] ' + msg); } catch (e) {} }

  function toast(msg) {
    try {
      var t = document.getElementById('arp-toast');
      if (!t) return;
      t.textContent = msg;
      t.style.opacity = '1';
      setTimeout(function () { t.style.opacity = '0'; }, 3400);
    } catch (e) {}
  }

  function pad(n) { return (n < 10 ? '0' : '') + n; }
  function playtimeText(frames) {
    var s = Math.floor((frames || 0) / 60);
    return pad(Math.floor(s / 3600)) + ':' + pad(Math.floor(s / 60) % 60) + ':' + pad(s % 60);
  }

  function saveDir() {
    try { return N.saveDirPath(); } catch (e) { return ''; }
  }

  // Daftar fileN di folder save. MZ memakai .rmmzsave, MV memakai .rpgsave.
  function saveFiles() {
    var out = [], dir = saveDir(), names = [];
    if (!dir) return out;
    try { names = JSON.parse(N.fsList(dir) || '[]'); } catch (e) { return out; }
    names.forEach(function (n) {
      var m = /^file(\d+)\.(rmmzsave|rpgsave)$/i.exec(n);
      if (m) out.push({ id: parseInt(m[1], 10), name: n });
    });
    return out;
  }

  function isMZ() {
    var DM = window.DataManager, SM = window.StorageManager;
    return !!(SM && DM && SM.loadObject && DM.makeSavename);
  }

  function ready() {
    var DM = window.DataManager, SM = window.StorageManager;
    if (!DM || !SM || !SM.__arpStore || !window.$dataSystem || !window.JsonEx) return false;
    if (isMZ()) return !!DM._globalInfo && !!DM.saveGlobalInfo;
    return !!(SM.load && DM.loadGlobalInfo && DM.saveGlobalInfo);
  }

  function readContents(mz, id) {
    var DM = window.DataManager, SM = window.StorageManager;
    if (mz) return SM.loadObject(DM.makeSavename(id));
    return new Promise(function (resolve, reject) {
      try {
        var json = SM.load(id);
        resolve(json ? window.JsonEx.parse(json) : null);
      } catch (e) { reject(e); }
    });
  }

  // Susun info slot (judul, karakter, wajah, waktu main) dari isi file save.
  function makeInfo(c, mtime) {
    var DM = window.DataManager;
    var party = c && c.party, actors = c && c.actors, sys = c && c.system;
    var ids = (party && party._actors) || [], chars = [], faces = [], max = 4;
    try { if (window.Game_Party) max = window.Game_Party.prototype.maxBattleMembers.call({}) || 4; } catch (e) {}
    for (var i = 0; i < ids.length && chars.length < max; i++) {
      var a = actors && actors._data && actors._data[ids[i]];
      if (!a) continue;
      chars.push([a._characterName || '', a._characterIndex || 0]);
      faces.push([a._faceName || '', a._faceIndex || 0]);
    }
    var info = {
      title: window.$dataSystem.gameTitle,
      characters: chars,
      faces: faces,
      playtime: playtimeText(sys && sys._framesOnSave),
      timestamp: mtime || Date.now()
    };
    if (typeof DM._globalId !== 'undefined') info.globalId = DM._globalId;   // hanya MV
    return info;
  }

  function refreshTitle() {
    try {
      var sc = window.SceneManager && window.SceneManager._scene;
      if (sc && sc._commandWindow && sc._commandWindow.refresh) sc._commandWindow.refresh();
    } catch (e) {}
  }

  var running = false;

  function repair() {
    if (running) return Promise.resolve(0);
    var DM = window.DataManager;
    var mz = isMZ();
    var info = mz ? DM._globalInfo : DM.loadGlobalInfo();
    if (!info) return Promise.resolve(0);
    var maxS = 99999;
    try { if (DM.maxSavefiles) maxS = DM.maxSavefiles(); } catch (e) {}
    var dir = saveDir();

    var missing = saveFiles().filter(function (f) {
      return !info[f.id] && f.id <= maxS && f.id >= (mz ? 0 : 1);
    });
    if (!missing.length) return Promise.resolve(0);

    running = true;
    var added = 0, chain = Promise.resolve();
    missing.forEach(function (f) {
      chain = chain.then(function () {
        return readContents(mz, f.id).then(function (c) {
          if (!c) return;
          var st = null;
          try { st = JSON.parse(N.fsStat(dir + '/' + f.name)); } catch (e) {}
          info[f.id] = makeInfo(c, st && st.m);
          added++;
        }, function (err) {
          log('W', 'slot ' + f.id + ' tidak bisa dibaca: ' + err);
        });
      });
    });
    return chain.then(function () {
      if (!added) return 0;
      var saved = mz ? DM.saveGlobalInfo() : DM.saveGlobalInfo(info);
      return Promise.resolve(saved).then(function () { return added; }, function () { return added; });
    }).then(function (n) {
      running = false;
      return n;
    }, function (e) {
      running = false;
      throw e;
    });
  }

  function run(showEmpty) {
    return repair().then(function (n) {
      if (n > 0) {
        log('W', n + ' slot dipulihkan dari folder save');
        toast(tt('Daftar save dipulihkan: ' + n + ' slot ditemukan', 'Save list restored: ' + n + ' slots found'));
        refreshTitle();
      } else if (showEmpty) {
        toast(tt('Tidak ada slot yang perlu dipulihkan', 'No slots needed restoring'));
      }
      return n;
    }, function (e) {
      log('E', 'pulihkan daftar save gagal: ' + (e && e.stack || e));
      return 0;
    });
  }

  // bisa dipanggil lagi dari konsol: __arpRepairSaves()
  window.__arpRepairSaves = function () { return run(true); };

  // Tunggu sampai game selesai memuat daftar slot, lalu jalankan sekali.
  var tries = 0;
  var timer = setInterval(function () {
    tries++;
    if (tries > 240) { clearInterval(timer); return; }
    if (!ready()) return;
    clearInterval(timer);
    run(false);
  }, 500);
})();
