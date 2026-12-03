/*
 * ArupijiPlay - shim lingkungan NW.js untuk WebView Android.
 *
 * Dipasang SEBELUM skrip game dijalankan (GameActivity menyisipkannya ke index.html dan js/main.js),
 * supaya plugin yang memanggil require('fs'), require('path'), require('nw.gui'), process, nw,
 * Buffer dan sejenisnya tidak crash dengan "require is not defined".
 *
 * Penting: engine RPG Maker menganggap dirinya jalan di NW.js kalau
 *   typeof require === 'function' && typeof process === 'object'
 * Di sini process sengaja dibuat sebagai FUNCTION (bukan object), jadi Utils.isNwjs() tetap false
 * dan penyimpanan lewat inject.js tidak terganggu.
 */
(function () {
  'use strict';

  var root = typeof window !== 'undefined' ? window : globalThis;
  if (root.__arpShim) return;
  root.__arpShim = true;

  var N = null;
  try { N = root.ArupijiNative || null; } catch (e) {}

  var warned = {};
  function warnOnce(key, msg) {
    if (warned[key]) return;
    warned[key] = true;
    try { console.warn('[shim] ' + msg); } catch (e) {}
  }
  function hasOwn(o, k) { return Object.prototype.hasOwnProperty.call(o, k); }
  function has(name) { return !!(N && N[name]); }
  function exitGame() { try { if (has('exitGame')) N.exitGame(); } catch (e) {} }

  var GAME_DIR = (function () {
    try {
      var p = decodeURIComponent(root.location.pathname || '/');
      var i = p.lastIndexOf('/');
      return i > 0 ? p.slice(0, i) : '/';
    } catch (e) { return '/'; }
  })();

  function dataPath() {
    try { if (has('saveDirPath')) return N.saveDirPath(); } catch (e) {}
    return GAME_DIR;
  }

  /* ------------------------------------------------------------ objek pengganti */

  // Objek "apa saja": properti dan pemanggilan apa pun aman dan tidak melempar error.
  function makeStub(label, seed) {
    var store = {};
    if (seed) { for (var sk in seed) { if (hasOwn(seed, sk)) store[sk] = seed[sk]; } }
    var target = function () {};
    return new Proxy(target, {
      get: function (t, k) {
        if (typeof k === 'symbol') return k === Symbol.toPrimitive ? function () { return ''; } : undefined;
        if (k === 'then' || k === 'toJSON') return undefined;
        if (hasOwn(store, k)) return store[k];
        if (k === 'toString') return function () { return '[' + label + ']'; };
        if (k !== 'caller' && k !== 'callee' && k !== 'arguments' && (k in t)) return t[k];
        var child = makeStub(label + '.' + k);
        store[k] = child;
        return child;
      },
      set: function (t, k, v) { store[k] = v; return true; },
      has: function (t, k) { return hasOwn(store, k) || (k in t); },
      deleteProperty: function (t, k) { delete store[k]; return true; },
      apply: function () { return makeStub(label + '()'); },
      construct: function () { return makeStub(label + '#new'); }
    });
  }

  // Objek asli, tapi anggota yang tidak ada diganti stub supaya tidak crash saat dipanggil.
  function soft(obj, label) {
    var extra = {};
    return new Proxy(obj, {
      get: function (t, k) {
        if (typeof k === 'symbol' || (k in t)) return t[k];
        if (k === 'then') return undefined;
        if (!hasOwn(extra, k)) extra[k] = makeStub(label + '.' + k);
        return extra[k];
      }
    });
  }

  function fsErr(code, syscall, p) {
    var msgs = {
      ENOENT: 'no such file or directory', EACCES: 'permission denied', EISDIR: 'illegal operation on a directory',
      ENOTDIR: 'not a directory', EEXIST: 'file already exists'
    };
    var e = new Error(code + ': ' + (msgs[code] || code) + ", " + syscall + " '" + p + "'");
    e.code = code;
    e.errno = code === 'ENOENT' ? -2 : -1;
    e.syscall = syscall;
    e.path = p;
    return e;
  }

  /* ------------------------------------------------------------------- path */

  function normArr(parts, allowAbove) {
    var res = [];
    for (var i = 0; i < parts.length; i++) {
      var p = parts[i];
      if (!p || p === '.') continue;
      if (p === '..') {
        if (res.length && res[res.length - 1] !== '..') res.pop();
        else if (allowAbove) res.push('..');
      } else {
        res.push(p);
      }
    }
    return res;
  }
  function slashes(p) { return String(p == null ? '' : p).replace(/\\/g, '/'); }

  var P = {
    sep: '/',
    delimiter: ':',
    normalize: function (p) {
      p = slashes(p);
      var abs = p.charAt(0) === '/';
      var trail = p.charAt(p.length - 1) === '/';
      var out = normArr(p.split('/'), !abs).join('/');
      if (!out && !abs) out = '.';
      if (out && trail) out += '/';
      return (abs ? '/' : '') + out;
    },
    join: function () {
      var parts = [];
      for (var i = 0; i < arguments.length; i++) { var s = slashes(arguments[i]); if (s) parts.push(s); }
      return P.normalize(parts.join('/'));
    },
    resolve: function () {
      var resolved = '', abs = false;
      for (var i = arguments.length - 1; i >= -1 && !abs; i--) {
        var p = i >= 0 ? slashes(arguments[i]) : GAME_DIR;
        if (!p) continue;
        resolved = p + '/' + resolved;
        abs = p.charAt(0) === '/';
      }
      var out = normArr(resolved.split('/'), !abs).join('/');
      return ((abs ? '/' : '') + out) || '.';
    },
    isAbsolute: function (p) { return slashes(p).charAt(0) === '/'; },
    dirname: function (p) {
      var s = slashes(p);
      if (!s) return '.';
      var t = s.replace(/\/+$/, '');
      if (!t) return '/';
      var i = t.lastIndexOf('/');
      if (i < 0) return '.';
      if (i === 0) return '/';
      return t.slice(0, i).replace(/\/+$/, '') || '/';
    },
    basename: function (p, ext) {
      var s = slashes(p).replace(/\/+$/, '');
      var b = s.slice(s.lastIndexOf('/') + 1);
      if (ext && b.length > ext.length && b.slice(-ext.length) === ext) b = b.slice(0, -ext.length);
      return b;
    },
    extname: function (p) {
      var b = P.basename(p);
      var i = b.lastIndexOf('.');
      return i <= 0 ? '' : b.slice(i);
    },
    relative: function (from, to) {
      var a = P.resolve(from).split('/').filter(Boolean);
      var b = P.resolve(to).split('/').filter(Boolean);
      var i = 0;
      while (i < a.length && i < b.length && a[i] === b[i]) i++;
      var up = [];
      for (var k = i; k < a.length; k++) up.push('..');
      return up.concat(b.slice(i)).join('/');
    },
    parse: function (p) {
      var s = slashes(p);
      var base = P.basename(s), ext = P.extname(s);
      var dir = s.indexOf('/') < 0 ? '' : P.dirname(s);
      return { root: s.charAt(0) === '/' ? '/' : '', dir: dir, base: base, ext: ext, name: ext ? base.slice(0, -ext.length) : base };
    },
    format: function (o) {
      var dir = o.dir || o.root || '';
      var base = o.base || ((o.name || '') + (o.ext || ''));
      if (!dir) return base;
      return dir === o.root ? dir + base : dir + '/' + base;
    }
  };
  P.posix = P;
  P.win32 = P;
  var pathmod = soft(P, 'path');

  /* ------------------------------------------------------- encoding dan Buffer */

  var te = typeof TextEncoder !== 'undefined' ? new TextEncoder() : null;
  var td = typeof TextDecoder !== 'undefined' ? new TextDecoder('utf-8') : null;

  function utf8Bytes(s) {
    if (te) return te.encode(s);
    var bin = unescape(encodeURIComponent(s)), out = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }
  function utf8Text(u8) {
    if (td) return td.decode(u8);
    var bin = '';
    for (var i = 0; i < u8.length; i++) bin += String.fromCharCode(u8[i]);
    try { return decodeURIComponent(escape(bin)); } catch (e) { return bin; }
  }
  function bytesToB64(u8) {
    var s = '';
    for (var i = 0; i < u8.length; i += 0x8000) s += String.fromCharCode.apply(null, u8.subarray(i, i + 0x8000));
    return btoa(s);
  }
  function b64ToBytes(str) {
    var bin = atob(String(str).replace(/[\r\n\s]/g, '')), out = new Uint8Array(bin.length);
    for (var i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
    return out;
  }
  function bytesToString(u8, enc) {
    enc = String(enc || 'utf8').toLowerCase();
    var i, s;
    if (enc === 'base64') return bytesToB64(u8);
    if (enc === 'hex') {
      s = '';
      for (i = 0; i < u8.length; i++) s += (u8[i] < 16 ? '0' : '') + u8[i].toString(16);
      return s;
    }
    if (enc === 'binary' || enc === 'latin1' || enc === 'ascii') {
      s = '';
      for (i = 0; i < u8.length; i++) s += String.fromCharCode(enc === 'ascii' ? u8[i] & 127 : u8[i]);
      return s;
    }
    return utf8Text(u8);
  }
  function stringToBytes(str, enc) {
    enc = String(enc || 'utf8').toLowerCase();
    var i, out;
    if (enc === 'base64') return b64ToBytes(str);
    if (enc === 'hex') {
      out = new Uint8Array(Math.floor(str.length / 2));
      for (i = 0; i < out.length; i++) out[i] = parseInt(str.substr(i * 2, 2), 16) || 0;
      return out;
    }
    if (enc === 'binary' || enc === 'latin1' || enc === 'ascii') {
      out = new Uint8Array(str.length);
      for (i = 0; i < str.length; i++) out[i] = str.charCodeAt(i) & 255;
      return out;
    }
    return utf8Bytes(str);
  }
  function toU8(data) {
    if (data instanceof ArrayBuffer) return new Uint8Array(data);
    if (ArrayBuffer.isView(data)) return new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
    if (Array.isArray(data)) return Uint8Array.from(data);
    return utf8Bytes(String(data));
  }

  var BufProto = Object.create(Uint8Array.prototype);
  function asBuf(u8) { Object.setPrototypeOf(u8, BufProto); return u8; }
  BufProto.toString = function (enc, s, e) {
    var v = (s || e !== undefined) ? this.subarray(s || 0, e === undefined ? this.length : e) : this;
    return bytesToString(v, enc);
  };
  BufProto.toJSON = function () { return { type: 'Buffer', data: Array.prototype.slice.call(this) }; };
  BufProto.equals = function (o) {
    if (!o || o.length !== this.length) return false;
    for (var i = 0; i < this.length; i++) { if (this[i] !== o[i]) return false; }
    return true;
  };
  BufProto.slice = function (s, e) { return asBuf(this.subarray(s, e)); };

  function Buffer(a, b) { return Buffer.from(a, b); }
  Buffer.from = function (v, enc) {
    if (typeof v === 'string') return asBuf(new Uint8Array(stringToBytes(v, enc)));
    if (v instanceof ArrayBuffer) return asBuf(new Uint8Array(v.slice(0)));
    if (ArrayBuffer.isView(v)) return asBuf(new Uint8Array(v.buffer.slice(v.byteOffset, v.byteOffset + v.byteLength)));
    if (Array.isArray(v)) return asBuf(Uint8Array.from(v));
    if (v && v.type === 'Buffer' && Array.isArray(v.data)) return asBuf(Uint8Array.from(v.data));
    throw new TypeError('Buffer.from: tipe data tidak didukung');
  };
  Buffer.alloc = function (n, fill) {
    var b = asBuf(new Uint8Array(n));
    if (typeof fill === 'number' && fill !== 0) b.fill(fill);
    return b;
  };
  Buffer.allocUnsafe = Buffer.alloc;
  Buffer.isBuffer = function (o) { return !!o && Object.getPrototypeOf(o) === BufProto; };
  Buffer.byteLength = function (s, enc) { return typeof s === 'string' ? stringToBytes(s, enc).length : (s.byteLength || s.length || 0); };
  Buffer.concat = function (list, total) {
    var n = 0, i;
    for (i = 0; i < list.length; i++) n += list[i].length;
    if (typeof total === 'number') n = total;
    var out = Buffer.alloc(n), off = 0;
    for (i = 0; i < list.length && off < n; i++) { out.set(list[i].subarray(0, n - off), off); off += list[i].length; }
    return out;
  };
  Buffer.prototype = BufProto;

  /* ----------------------------------------------------------------- events */

  function EventEmitter() { this._ev = {}; }
  var EP = EventEmitter.prototype;
  EP.on = EP.addListener = function (n, f) {
    this._ev = this._ev || {};
    (this._ev[n] = this._ev[n] || []).push(f);
    return this;
  };
  EP.once = function (n, f) {
    var self = this;
    function w() { self.removeListener(n, w); return f.apply(self, arguments); }
    w.listener = f;
    return this.on(n, w);
  };
  EP.off = EP.removeListener = function (n, f) {
    var l = this._ev && this._ev[n];
    if (!l) return this;
    for (var i = l.length - 1; i >= 0; i--) { if (l[i] === f || l[i].listener === f) { l.splice(i, 1); break; } }
    return this;
  };
  EP.removeAllListeners = function (n) {
    if (!this._ev) return this;
    if (n === undefined) this._ev = {}; else delete this._ev[n];
    return this;
  };
  EP.emit = function (n) {
    var l = this._ev && this._ev[n];
    if (!l || !l.length) return false;
    var a = Array.prototype.slice.call(arguments, 1);
    l.slice().forEach(function (f) { try { f.apply(this, a); } catch (e) { warnOnce('emit', 'listener error: ' + e); } }, this);
    return true;
  };
  EP.listeners = function (n) { return (this._ev && this._ev[n] ? this._ev[n].slice() : []); };
  EP.listenerCount = function (n) { return this.listeners(n).length; };
  EP.setMaxListeners = function () { return this; };
  EventEmitter.EventEmitter = EventEmitter;
  EventEmitter.defaultMaxListeners = 10;

  /* --------------------------------------------------------------------- fs */

  function toPath(p) {
    if (p && typeof p === 'object') {
      if (typeof p.pathname === 'string' && typeof p.href === 'string') p = p.pathname;
      else if (typeof p.toString === 'function') p = p.toString();
    }
    p = slashes(p);
    if (/^file:\/\//i.test(p)) {
      p = p.replace(/^file:\/\//i, '');
      try { p = decodeURIComponent(p); } catch (e) {}
    }
    return P.resolve(p);
  }

  function nstat(abs) {
    try {
      if (has('fsStat')) {
        var r = N.fsStat(abs);
        if (r) return JSON.parse(r);
      }
    } catch (e) {}
    return null;
  }

  function xhrText(abs, binary) {
    var x = new XMLHttpRequest();
    x.open('GET', 'file://' + abs.split('/').map(encodeURIComponent).join('/'), false);
    x.overrideMimeType(binary ? 'text/plain; charset=x-user-defined' : 'text/plain; charset=utf-8');
    x.send(null);
    if (x.status >= 400) throw new Error('HTTP ' + x.status);
    return x.responseText;
  }
  function readBytes(abs) {
    var t = xhrText(abs, true), out = new Uint8Array(t.length);
    for (var i = 0; i < t.length; i++) out[i] = t.charCodeAt(i) & 255;
    return out;
  }
  function fileExistsGuess(abs) {
    var st = nstat(abs);
    if (st) return !!st.e;
    try { xhrText(abs, false); return true; } catch (e) { return false; }
  }

  function makeStats(st) {
    var m = st.m || 0, dir = !!st.d;
    return {
      size: st.s || 0, mtimeMs: m, mtime: new Date(m), atime: new Date(m), ctime: new Date(m), birthtime: new Date(m),
      mode: dir ? 16877 : 33188,
      isFile: function () { return !dir; },
      isDirectory: function () { return dir; },
      isSymbolicLink: function () { return false; },
      isFIFO: function () { return false; },
      isSocket: function () { return false; }
    };
  }
  function statOf(abs, sys) {
    var st = nstat(abs);
    if (st === null) {
      try { var t = xhrText(abs, false); return { e: true, d: false, s: t.length, m: 0 }; }
      catch (e) { throw fsErr('ENOENT', sys, abs); }
    }
    if (!st.e) throw fsErr('ENOENT', sys, abs);
    return st;
  }
  function encOf(o) { return typeof o === 'string' ? o : ((o && o.encoding) || null); }

  function doWrite(p, data, opts, append) {
    var abs = toPath(p), enc = encOf(opts) || 'utf8', ok = false;
    if (!has('fsWrite')) throw fsErr('EACCES', 'open', abs);
    if (typeof data === 'string' && (enc === 'utf8' || enc === 'utf-8')) {
      ok = N.fsWrite(abs, data, false, !!append);
    } else {
      var u8 = typeof data === 'string' ? stringToBytes(data, enc) : toU8(data);
      ok = N.fsWrite(abs, bytesToB64(u8), true, !!append);
    }
    if (!ok) throw fsErr('EACCES', 'open', abs);
  }

  var fs = {
    constants: { F_OK: 0, R_OK: 4, W_OK: 2, X_OK: 1 },
    F_OK: 0, R_OK: 4, W_OK: 2, X_OK: 1,
    existsSync: function (p) {
      try { statOf(toPath(p), 'stat'); return true; } catch (e) { return false; }
    },
    statSync: function (p) { return makeStats(statOf(toPath(p), 'stat')); },
    lstatSync: function (p) { return makeStats(statOf(toPath(p), 'lstat')); },
    accessSync: function (p) { statOf(toPath(p), 'access'); },
    realpathSync: function (p) { return toPath(p); },
    readFileSync: function (p, opts) {
      var abs = toPath(p), enc = encOf(opts);
      var st = nstat(abs);
      if (st && st.e && st.d) throw fsErr('EISDIR', 'read', abs);
      if (st && !st.e) throw fsErr('ENOENT', 'open', abs);
      try {
        if (!enc || enc === 'buffer') return asBuf(readBytes(abs));
        var el = String(enc).toLowerCase();
        if (el === 'utf8' || el === 'utf-8') return xhrText(abs, false);
        return bytesToString(readBytes(abs), el);
      } catch (e) {
        throw fsErr('ENOENT', 'open', abs);
      }
    },
    writeFileSync: function (p, data, opts) { doWrite(p, data, opts, false); },
    appendFileSync: function (p, data, opts) { doWrite(p, data, opts, true); },
    readdirSync: function (p, opts) {
      var abs = toPath(p), st = nstat(abs);
      if (st && !st.e) throw fsErr('ENOENT', 'scandir', abs);
      if (st && st.e && !st.d) throw fsErr('ENOTDIR', 'scandir', abs);
      var names = [];
      try { if (has('fsList')) names = JSON.parse(N.fsList(abs) || '[]'); } catch (e) {}
      if (opts && opts.withFileTypes) {
        return names.map(function (n) {
          var cs = nstat(abs + '/' + n) || { e: true, d: false };
          return { name: n, isFile: function () { return !cs.d; }, isDirectory: function () { return !!cs.d; } };
        });
      }
      return names;
    },
    mkdirSync: function (p, opts) {
      var abs = toPath(p), st = nstat(abs);
      if (st && st.e) {
        if (opts && opts.recursive) return;
        throw fsErr('EEXIST', 'mkdir', abs);
      }
      if (!has('fsMkdir')) return;
      if (!N.fsMkdir(abs)) throw fsErr('EACCES', 'mkdir', abs);
    },
    unlinkSync: function (p) {
      var abs = toPath(p);
      statOf(abs, 'unlink');
      if (!has('fsRemove') || !N.fsRemove(abs, false)) throw fsErr('EACCES', 'unlink', abs);
    },
    rmdirSync: function (p, opts) {
      var abs = toPath(p);
      statOf(abs, 'rmdir');
      if (!has('fsRemove') || !N.fsRemove(abs, !!(opts && opts.recursive))) throw fsErr('EACCES', 'rmdir', abs);
    },
    rmSync: function (p, opts) {
      var abs = toPath(p);
      var st = nstat(abs);
      if (st && !st.e) { if (opts && opts.force) return; throw fsErr('ENOENT', 'rm', abs); }
      if (!has('fsRemove') || !N.fsRemove(abs, !!(opts && opts.recursive))) throw fsErr('EACCES', 'rm', abs);
    },
    renameSync: function (a, b) {
      var from = toPath(a), to = toPath(b);
      statOf(from, 'rename');
      if (!has('fsRename') || !N.fsRename(from, to)) throw fsErr('EACCES', 'rename', from);
    },
    copyFileSync: function (a, b) {
      var from = toPath(a);
      statOf(from, 'copyfile');
      doWrite(b, readBytes(from), null, false);
    },
    chmodSync: function () {}, chownSync: function () {}, utimesSync: function () {},
    closeSync: function () {}, fsyncSync: function () {},
    watch: function () { return makeStub('fs.watcher'); },
    watchFile: function () {}, unwatchFile: function () {}
  };
  fs.exists = function (p, cb) {
    var r = fs.existsSync(p);
    if (typeof cb === 'function') setTimeout(function () { cb(r); }, 0);
  };
  var FS_ASYNC = ['readFile', 'writeFile', 'appendFile', 'readdir', 'stat', 'lstat', 'mkdir', 'unlink', 'rmdir', 'rm',
    'rename', 'copyFile', 'access', 'realpath'];
  fs.promises = {};
  FS_ASYNC.forEach(function (n) {
    var sync = fs[n + 'Sync'];
    fs[n] = function () {
      var a = Array.prototype.slice.call(arguments);
      var cb = typeof a[a.length - 1] === 'function' ? a.pop() : null;
      var err = null, res;
      try { res = sync.apply(fs, a); } catch (e) { err = e; }
      if (cb) setTimeout(function () { if (err) cb(err); else cb(null, res); }, 0);
    };
    fs.promises[n] = function () {
      var a = arguments;
      return new Promise(function (resolve, reject) {
        try { resolve(sync.apply(fs, a)); } catch (e) { reject(e); }
      });
    };
  });
  var fsmod = soft(fs, 'fs');

  /* ------------------------------------------------------------ os, util dll */

  var os = {
    EOL: '\n',
    platform: function () { return 'linux'; },
    type: function () { return 'Linux'; },
    arch: function () { return 'arm64'; },
    release: function () { return '0'; },
    hostname: function () { return 'android'; },
    homedir: function () { return dataPath(); },
    tmpdir: function () { return dataPath() + '/tmp'; },
    cpus: function () { return []; },
    totalmem: function () { return 0; },
    freemem: function () { return 0; },
    uptime: function () { return 0; },
    endianness: function () { return 'LE'; },
    networkInterfaces: function () { return {}; },
    userInfo: function () { return { username: 'user', homedir: dataPath() }; }
  };

  var util = {
    inspect: function (o) {
      if (typeof o === 'string') return o;
      try { return JSON.stringify(o); } catch (e) { return String(o); }
    },
    format: function (f) {
      var args = Array.prototype.slice.call(arguments, 1), i = 0;
      if (typeof f !== 'string') return [f].concat(args).map(function (x) { return util.inspect(x); }).join(' ');
      var s = f.replace(/%[sdifjoO%]/g, function (m) {
        if (m === '%%') return '%';
        if (i >= args.length) return m;
        var v = args[i++];
        if (m === '%s') return String(v);
        if (m === '%d') return String(Number(v));
        if (m === '%i') return String(parseInt(v, 10));
        if (m === '%f') return String(parseFloat(v));
        return util.inspect(v);
      });
      for (; i < args.length; i++) s += ' ' + util.inspect(args[i]);
      return s;
    },
    inherits: function (c, s) { c.super_ = s; Object.setPrototypeOf(c.prototype, s.prototype); },
    promisify: function (fn) {
      return function () {
        var a = Array.prototype.slice.call(arguments), self = this;
        return new Promise(function (resolve, reject) {
          a.push(function (err, v) { if (err) reject(err); else resolve(v); });
          fn.apply(self, a);
        });
      };
    },
    deprecate: function (fn) { return fn; },
    isArray: Array.isArray,
    TextEncoder: root.TextEncoder,
    TextDecoder: root.TextDecoder
  };

  var cryptoMod = {
    randomBytes: function (n) {
      var u8 = new Uint8Array(n);
      if (root.crypto && root.crypto.getRandomValues) root.crypto.getRandomValues(u8);
      else for (var i = 0; i < n; i++) u8[i] = Math.floor(Math.random() * 256);
      return asBuf(u8);
    }
  };

  /* ---------------------------------------------------------------- process */

  var mainModule = { id: '.', filename: GAME_DIR + '/index.html', exports: {}, loaded: true, children: [], paths: [] };

  // function, bukan object: lihat catatan di bagian atas file
  var proc = function process() {};
  var procEvents = new EventEmitter();
  ['on', 'once', 'off', 'addListener', 'removeListener', 'removeAllListeners', 'emit', 'listeners', 'listenerCount', 'setMaxListeners']
    .forEach(function (n) {
      proc[n] = function () {
        var r = procEvents[n].apply(procEvents, arguments);
        return r === procEvents ? proc : r;
      };
    });
  proc.browser = true;
  proc.platform = 'linux';
  proc.arch = 'arm64';
  proc.version = 'v0.0.0';
  proc.versions = {};
  proc.release = {};
  proc.env = {};
  proc.argv = [];
  proc.execArgv = [];
  proc.execPath = '/';
  proc.pid = 1;
  proc.title = 'browser';
  proc.mainModule = mainModule;
  proc.stdout = { write: function () { return true; }, isTTY: false };
  proc.stderr = { write: function () { return true; }, isTTY: false };
  proc.cwd = function () { return GAME_DIR; };
  proc.chdir = function () {};
  proc.exit = function () { exitGame(); };
  proc.abort = proc.exit;
  proc.emitWarning = function () {};
  proc.uptime = function () { return (Date.now() - startTime) / 1000; };
  proc.memoryUsage = function () { return { rss: 0, heapTotal: 0, heapUsed: 0, external: 0 }; };
  proc.cpuUsage = function () { return { user: 0, system: 0 }; };
  proc.nextTick = function (fn) {
    var a = Array.prototype.slice.call(arguments, 1);
    setTimeout(function () { fn.apply(null, a); }, 0);
  };
  proc.hrtime = function (prev) {
    var t = (root.performance && root.performance.now) ? root.performance.now() : Date.now();
    var s = Math.floor(t / 1000), n = Math.floor((t % 1000) * 1e6);
    if (prev) { s -= prev[0]; n -= prev[1]; if (n < 0) { s--; n += 1e9; } }
    return [s, n];
  };
  var startTime = Date.now();

  /* --------------------------------------------------------------------- nw */

  function screenInfo() {
    var w = root.innerWidth || 0, h = root.innerHeight || 0;
    return {
      id: 0, bounds: { x: 0, y: 0, width: w, height: h }, work_area: { x: 0, y: 0, width: w, height: h },
      scaleFactor: root.devicePixelRatio || 1, isBuiltIn: true
    };
  }
  var winStub = makeStub('nw.Window.instance', {
    x: 0, y: 0, width: root.innerWidth || 0, height: root.innerHeight || 0, zoomLevel: 0,
    isFullscreen: false, isTransparent: false, isKioskMode: false, isAlwaysOnTop: false,
    menu: null, window: root, close: exitGame
  });
  var nw = makeStub('nw', {
    App: makeStub('nw.App', {
      argv: [], fullArgv: [], filteredArgv: [], dataPath: dataPath(), startPath: GAME_DIR,
      manifest: { name: 'game', main: 'index.html', window: {} },
      quit: exitGame, closeAllWindows: exitGame, clearCache: function () {}
    }),
    Window: makeStub('nw.Window', {
      get: function () { return winStub; },
      open: function (u, o, cb) {
        if (typeof cb === 'function') { try { cb(winStub); } catch (e) {} }
        return winStub;
      }
    }),
    Shell: makeStub('nw.Shell', { openExternal: function () {}, openItem: function () {}, showItemInFolder: function () {} }),
    Screen: makeStub('nw.Screen', { Init: function () {}, screens: [screenInfo()], on: function () {} }),
    Clipboard: makeStub('nw.Clipboard', {
      get: function () {
        return makeStub('nw.Clipboard.instance', {
          get: function () { return ''; }, set: function () {}, clear: function () {}, readAvailableTypes: function () { return []; }
        });
      }
    })
  });

  /* ---------------------------------------------------------------- require */

  var builtinCache = {};
  var modCache = {};
  var builtins = {
    fs: function () { return fsmod; },
    'fs/promises': function () { return fs.promises; },
    path: function () { return pathmod; },
    os: function () { return soft(os, 'os'); },
    util: function () { return soft(util, 'util'); },
    events: function () { return EventEmitter; },
    process: function () { return proc; },
    buffer: function () { return { Buffer: Buffer }; },
    crypto: function () { return soft(cryptoMod, 'crypto'); },
    timers: function () { return { setTimeout: setTimeout, clearTimeout: clearTimeout, setInterval: setInterval, clearInterval: clearInterval }; },
    'nw.gui': function () { return nw; },
    nw: function () { return nw; }
  };
  var STUBBED = ['child_process', 'zlib', 'http', 'https', 'net', 'tls', 'dgram', 'dns', 'stream', 'readline', 'url',
    'querystring', 'string_decoder', 'assert', 'vm', 'module', 'electron', 'cluster', 'worker_threads', 'perf_hooks',
    'v8', 'tty', 'punycode'];

  function isFilePath(n) { return /^(\.{1,2}\/|\/)/.test(n); }

  function loadFile(abs, orig) {
    var cands = [abs, abs + '.js', abs + '.json', abs + '/index.js'], file = null;
    for (var i = 0; i < cands.length; i++) {
      var st = nstat(cands[i]);
      var ok = st ? (st.e && !st.d) : fileExistsGuess(cands[i]);
      if (ok) { file = cands[i]; break; }
    }
    if (!file) {
      var e = new Error("Cannot find module '" + orig + "'");
      e.code = 'MODULE_NOT_FOUND';
      throw e;
    }
    if (hasOwn(modCache, file)) return modCache[file].exports;
    var code = xhrText(file, false);
    var mod = { id: file, filename: file, exports: {}, loaded: false, children: [], paths: [] };
    modCache[file] = mod;
    try {
      if (/\.json$/i.test(file)) {
        mod.exports = JSON.parse(code.replace(/^\uFEFF/, ''));
      } else {
        var dir = P.dirname(file);
        var fn = new Function('exports', 'require', 'module', '__filename', '__dirname', code + '\n//# sourceURL=' + file);
        fn.call(mod.exports, mod.exports, makeRequire(dir), mod, file, dir);
      }
    } catch (err) {
      delete modCache[file];
      throw err;
    }
    mod.loaded = true;
    return mod.exports;
  }

  function requireFrom(name, baseDir) {
    name = String(name);
    if (name.indexOf('node:') === 0) name = name.slice(5);
    if (hasOwn(builtinCache, name)) return builtinCache[name];
    if (hasOwn(builtins, name)) { builtinCache[name] = builtins[name](); return builtinCache[name]; }
    if (STUBBED.indexOf(name) >= 0) { builtinCache[name] = makeStub('module:' + name); return builtinCache[name]; }
    if (isFilePath(name)) return loadFile(P.resolve(baseDir, name), name);
    warnOnce('mod:' + name, 'modul "' + name + '" tidak tersedia di Android, dipakai pengganti kosong');
    builtinCache[name] = makeStub('module:' + name);
    return builtinCache[name];
  }

  function makeRequire(dir) {
    var r = function require(n) { return requireFrom(n, dir); };
    r.resolve = function (n) { n = String(n); return isFilePath(n) ? P.resolve(dir, n) : n; };
    r.cache = modCache;
    r.main = mainModule;
    r.extensions = {};
    return r;
  }
  var req = makeRequire(GAME_DIR);
  nw.require = req;
  nw.process = proc;

  /* ---------------------------------------------------------------- pasang */

  function def(name, value) {
    if (typeof root[name] !== 'undefined') return;
    try {
      Object.defineProperty(root, name, { value: value, writable: true, configurable: true, enumerable: false });
    } catch (e) {
      try { root[name] = value; } catch (e2) {}
    }
  }
  def('require', req);
  def('process', proc);
  def('nw', nw);
  def('global', root);
  def('Buffer', Buffer);
  def('setImmediate', function (fn) {
    var a = Array.prototype.slice.call(arguments, 1);
    return setTimeout(function () { fn.apply(null, a); }, 0);
  });
  def('clearImmediate', function (id) { clearTimeout(id); });

  root.__arpShimInfo = { dir: GAME_DIR, readyState: (root.document && root.document.readyState) || '' };
})();
