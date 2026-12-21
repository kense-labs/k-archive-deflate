namespace archive_deflate;
import std;
struct Bits { pos: i64 = 0, error: bool = false, }
struct Tree { counts: i64[16] = [0; 16], items: i64[288] = [0; 288], depth: i64 = 0, }
inline fn deflate_diagnostic(rc: i64) -> const u8[:] {
    let errors: const u8[:][5] = ["ok", "invalid stream", "output limit", "trailing data", "invalid window"];
    if rc < 0 || rc >= 5 { return "unknown"; } return errors[rc];
}
inline fn bits(s: const u8[:], r: Bits&, n: i64) -> i64 {
    let slen = s.len;
    if n < 0 || n > 16 || r.pos < 0 || r.pos + n > (slen << 3) { r.error = true; return 0; }
    if n == 0 { return 0; }
    let bi = r.pos >> 3; let sh = r.pos & 7;
    var w: i64 = if bi >= 0 && bi < slen { s[bi] as i64 } else { 0 };
    if bi >= 0 && bi + 1 < slen { w |= (s[bi + 1] as i64) << 8; }
    if bi >= 0 && bi + 2 < slen { w |= (s[bi + 2] as i64) << 16; }
    r.pos += n;
    return (w >> sh) & ((1 << n) - 1);
}
fn tree(lengths: const i64[:], strict: bool, t: Tree&) -> bool {
    if lengths.len > 288 { return false; }
    var x = Tree { .. };
    for v in lengths { if v < 0 || v > 15 { return false; } if v > 0 { x.counts[v] += 1; if v > x.depth { x.depth = v; } } }
    var room = 1; var cumulative = 0; var cursor: i64[16] = [0; 16];
    let dep = if x.depth > 15 { 15 } else { x.depth };
    for j in dep {
        let cnt = x.counts[j + 1];
        room = (room << 1) - cnt; if room < 0 { return false; }
        cursor[j + 1] = cumulative; cumulative += cnt;
    }
    if room != 0 && (strict || x.depth > 1) { return false; }
    for v, i in lengths {
        if v > 0 && v < 16 {
            let ci = cursor[v];
            if ci >= 0 && ci < 288 { x.items[ci] = i; }
            cursor[v] = ci + 1;
        }
    }
    t = x; return true;
}
inline fn decode(s: const u8[:], r: Bits&, t: const Tree&) -> i64 {
    var residual = 0; var base = 0;
    let dep = if t.depth > 15 { 15 } else { t.depth };
    let slen = s.len;
    for j in dep {
        if r.pos < 0 || r.pos >= (slen << 3) { r.error = true; return -1; }
        let bi = r.pos >> 3; let b = if bi >= 0 && bi < slen { ((s[bi] as i64) >> (r.pos & 7)) & 1 } else { 0 }; r.pos += 1;
        residual = (residual << 1) | b;
        let count = t.counts[j + 1];
        if residual < count {
            let idx = base + residual;
            return if idx >= 0 && idx < 288 { t.items[idx] } else { -1 };
        }
        residual -= count; base += count;
    } return -1;
}
fn tables(s: const u8[:], r: Bits&, kind: i64, l: Tree&, d: Tree&) -> bool {
    var widths: i64[320] = [0; 320];
    if kind == 1 {
        for i in 144 { widths[i] = 8; }
        for i in 144..256 { widths[i] = 9; }
        for i in 256..280 { widths[i] = 7; }
        for i in 280..288 { widths[i] = 8; }
        for i in 32 { widths[288 + i] = 5; }
        return tree(widths[0..288], true, l) && tree(widths[288..320], true, d);
    }
    let nl = 257 + bits(s, r, 5); let nd = 1 + bits(s, r, 5); let nc = 4 + bits(s, r, 4);
    if r.error || nl > 286 || nd > 30 || nc > 19 { return false; }
    let order: i64[19] = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15];
    var codes: i64[19] = [0; 19]; for i in nc { let oi = order[i]; if oi >= 0 && oi < 19 { codes[oi] = bits(s, r, 3); } }
    var t = Tree { .. }; if r.error || !tree(codes[..], true, t) { return false; }
    var i = 0; let total = nl + nd;
    while i < total {
        let c = decode(s, r, t); if c < 0 { return false; }
        var value = 0; var run = 1;
        if c < 16 { value = c; }
        else if c == 16 { if i == 0 || i > 320 { return false; } value = widths[i - 1]; run = 3 + bits(s, r, 2); }
        else if c == 17 { run = 3 + bits(s, r, 3); }
        else { run = 11 + bits(s, r, 7); }
        if r.error || i + run > total { return false; }
        for j in run { if i + j < 320 { widths[i + j] = value; } } i += run;
    }
    return widths[256] != 0 && tree(widths[0..nl], false, l) && tree(widths[nl..total], false, d);
}
fn expand(s: const u8[:], r: Bits&, kind: i64, window: i64, limit: i64, b: u8[>..]&) -> i64 {
    if kind == 3 { return 1; }
    if kind == 0 {
        r.pos = ((r.pos + 7) >> 3) << 3;
        let n = bits(s, r, 16); let check = bits(s, r, 16);
        let bp = r.pos >> 3;
        if r.error || n + check != 65535 || bp < 0 || n > s.len - bp { return 1; }
        if n > limit - b.len { return 2; } b.append(s[bp..bp + n]); r.pos += n << 3; return 0;
    }
    var l = Tree { .. }; var d = Tree { .. }; if !tables(s, r, kind, l, d) { return 1; }
    let lengths: i64[29] = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258];
    loop {
        let sym = decode(s, r, l); if sym < 0 || sym > 285 { return 1; } if sym == 256 { return 0; }
        if sym < 256 { if b.len >= limit { return 2; } b.push(sym as! u8); continue; }
        let ix = sym - 257; let extra = if ix == 28 { 0 } else { max(0, (ix >> 2) - 1) };
        let len = lengths[ix] + bits(s, r, extra);
        let ds = decode(s, r, d); if ds < 0 || ds > 29 { return 1; }
        var distance = ds + 1;
        if ds >= 4 { let shift = (ds >> 1) - 1; distance = 1 + ((2 + (ds & 1)) << shift) + bits(s, r, shift); }
        if r.error || distance > b.len || distance > window { return 1; }
        if len > limit - b.len { return 2; }
        for j in len { let idx = b.len - distance; if idx >= 0 && idx < b.len { let byte = b[idx]; b.push(byte); } }
    }
}
fn decode_window(s: const u8[:], window: i64, limit: i64, out: u8[>..]&) -> i64 {
    if window < 1 || window > 32768 { return 4; }
    if limit < 0 || limit > 67108864 { return 2; }
    if s.len > 67108864 { return 1; }
    var r = Bits { .. }; var b: u8[>..] = [];
    loop {
        let last = bits(s, r, 1); let kind = bits(s, r, 2); if r.error { return 1; }
        let rc = expand(s, r, kind, window, limit, b); if rc != 0 { return rc; }
        if last == 1 { break; }
    }
    if ((r.pos + 7) >> 3) != s.len { return 3; }
    out.append(b); return 0;
}
inline fn decode_stream(s: const u8[:], limit: i64, out: u8[>..]&) -> i64 {
    return decode_window(s, 32768, limit, out);
}
fn decode_named(name: const u8[:], s: const u8[:], limit: i64, out: u8[>..]&) -> i64 {
    let n = name.len;
    if n == 0 || name[0] == '/' || name[n - 1] == '/' { return 1; }
    var slen = 0; var dots = 0;
    for i in n {
        let c = name[i];
        if c == 0 || c == 92 || c == 58 { return 1; }
        if c == '/' {
            if slen == 0 || (dots == slen && slen <= 2) { return 1; }
            slen = 0; dots = 0;
        } else {
            slen += 1; if c == '.' { dots += 1; }
        }
    }
    if dots == slen && slen <= 2 { return 1; }
    return decode_stream(s, limit, out);
}

fn encode_stored(data: const u8[:], limit: i64, out: u8[>..]&) -> i64 {
    if limit < 0 { return 2; }
    var tmp: u8[>..] = [];
    let n = data.len;
    if n == 0 {
        if 5 > limit { return 2; }
        tmp.push(1); tmp.push(0); tmp.push(0); tmp.push(255); tmp.push(255);
    } else {
        var pos = 0;
        while pos < n {
            var chunk = n - pos;
            if chunk > 65535 { chunk = 65535; }
            if tmp.len + 5 + chunk > limit { return 2; }
            let last: u8 = if pos + chunk >= n { 1 } else { 0 };
            let nlen = 65535 - chunk;
            tmp.push(last);
            tmp.push((chunk & 255) as u8); tmp.push(((chunk >> 8) & 255) as u8);
            tmp.push((nlen & 255) as u8); tmp.push(((nlen >> 8) & 255) as u8);
            tmp.append(data[pos..pos + chunk]);
            pos += chunk;
        }
    }
    out.append(tmp);
    return 0;
}

struct BitWriter { bits: i64 = 0, n: i64 = 0 }
inline fn bw_emit(dst: u8[>..]&, w: BitWriter&, value: i64, width: i64) {
    w.bits |= value << w.n; w.n += width;
    while w.n >= 8 { dst.push((w.bits & 255) as u8); w.bits >>= 8; w.n -= 8; }
}
inline fn bw_rev(code: i64, width: i64) -> i64 {
    var r = 0; for i in width { r = (r << 1) | ((code >> i) & 1); } return r;
}
inline fn bw_sym(dst: u8[>..]&, w: BitWriter&, v: i64) {
    if v < 144 { bw_emit(dst, w, bw_rev(v + 48, 8), 8); }
    else if v < 256 { bw_emit(dst, w, bw_rev(v + 256, 9), 9); }
    else if v < 280 { bw_emit(dst, w, bw_rev(v - 256, 7), 7); }
    else { bw_emit(dst, w, bw_rev(v - 88, 8), 8); }
}

fn encode_fixed(data: const u8[:], limit: i64, out: u8[>..]&) -> i64 {
    if limit < 0 { return 2; }
    var tmp: u8[>..] = [];
    var w = BitWriter { .. };
    bw_emit(tmp, w, 3, 3);
    for i in data.len {
        if tmp.len > limit { return 2; }
        bw_sym(tmp, w, data[i] as i64);
    }
    bw_sym(tmp, w, 256);
    if w.n > 0 { bw_emit(tmp, w, 0, 8 - w.n); }
    if tmp.len > limit { return 2; }
    out.append(tmp);
    return 0;
}
