// North is -Z. All shoreline control points, gate positions, routes and
// architectural sections use the same metre scale. No runtime dependencies.
// Install @napi-rs/canvas 1.2.1 and run node tools/cinematic/arena_plan.cjs.
function arenaSurvey(canvas, plate, screenWidth, night) {
  const c = canvas?.getContext('2d'),
    W = 2160,
    H = 1900
  if (canvas) {
    canvas.width = W
    canvas.height = H
  }
  const tau = Math.PI * 2,
    { cos, sin, sqrt, hypot, abs, min, max, round, floor, exp } = Math
  let seed = 712379
  function rand() {
    seed = (Math.imul(1664525, seed) + 1013904223) >>> 0
    return seed / 4294967296
  }
  const R = (a, b) => a + (b - a) * rand(),
    pick = (a) => a[floor(rand() * a.length)]
  const ink = '#382b22',
    deep = '#2a251d',
    gold = '#dfaa52',
    paper = '#f4e4be',
    red = '#89382a'
  const small = screenWidth < 500,
    body = max(36, round((12 * W) / screenWidth))
  function path(p, fill, stroke, w = 1, close = false) {
    c.beginPath()
    for (let i = 0; i < p.length; i++) c.lineTo(p[i][0], p[i][1])
    if (close) c.closePath()
    if (fill) {
      c.fillStyle = fill
      c.fill()
    }
    if (stroke) {
      c.lineWidth = w
      c.strokeStyle = stroke
      c.stroke()
    }
  }
  function oval(x, y, a, b, fill, stroke, w = 1) {
    c.beginPath()
    c.ellipse(x, y, a, b, 0, 0, tau)
    if (fill) {
      c.fillStyle = fill
      c.fill()
    }
    if (stroke) {
      c.lineWidth = w
      c.strokeStyle = stroke
      c.stroke()
    }
  }
  function rect(x, y, w, h, col) {
    c.fillStyle = col
    c.fillRect(x, y, w, h)
  }
  function word(t, x, y, h, col = ink, face = '', align = 'center', font = 'Georgia,serif') {
    c.fillStyle = col
    c.font = face + ' ' + h + 'px ' + font
    c.textAlign = align
    c.textBaseline = 'middle'
    c.fillText(t, x, y)
  }
  function polyline(p, closed = false, count = 14) {
    const out = [],
      n = p.length,
      at = (i) => p[closed ? (i + n) % n : min(n - 1, max(0, i))]
    for (let i = 0; i < n - (closed ? 0 : 1); i++) {
      const a = at(i - 1),
        b = at(i),
        d = at(i + 1),
        e = at(i + 2)
      for (let j = 0; j < count; j++) {
        const u = j / count
        out.push(
          [0, 1].map(
            (k) =>
              b[k] +
              0.5 *
                u *
                (d[k] -
                  a[k] +
                  u * (2 * a[k] - 5 * b[k] + 4 * d[k] - e[k] + u * (3 * b[k] - a[k] - 3 * d[k] + e[k]))),
          ),
        )
      }
    }
    if (!closed) out.push(p[n - 1])
    return out
  }
  // Shallow bights to the south, broken headlands to windward.
  const rough = polyline(
    [
      [-878, -55],
      [-906, -133],
      [-863, -197],
      [-870, -292],
      [-803, -344],
      [-757, -430],
      [-682, -448],
      [-662, -542],
      [-600, -564],
      [-577, -642],
      [-480, -695],
      [-427, -680],
      [-333, -731],
      [-255, -703],
      [-210, -652],
      [-122, -684],
      [-56, -747],
      [20, -743],
      [96, -784],
      [167, -750],
      [189, -675],
      [252, -638],
      [362, -659],
      [456, -611],
      [533, -614],
      [617, -539],
      [719, -511],
      [750, -427],
      [824, -336],
      [811, -280],
      [875, -212],
      [872, -149],
      [835, -102],
      [892, -18],
      [926, 95],
      [896, 184],
      [887, 269],
      [812, 314],
      [756, 299],
      [710, 339],
      [663, 448],
      [611, 526],
      [582, 621],
      [506, 700],
      [404, 734],
      [320, 697],
      [251, 702],
      [199, 745],
      [107, 714],
      [49, 667],
      [-32, 647],
      [-160, 683],
      [-250, 746],
      [-330, 760],
      [-431, 701],
      [-491, 681],
      [-541, 592],
      [-646, 538],
      [-705, 448],
      [-782, 425],
      [-802, 339],
      [-874, 268],
      [-887, 162],
      [-850, 81],
      [-796, 38],
    ],
    true,
    16,
  )
  const shore = rough.map(([x, y], i) => {
    const k = (y > 285 && x > -480 ? 2.2 : 9.8) * (sin(i * 1.53) * 0.4 + sin(i * 0.54) + R(-0.65, 0.65))
    return [x + (k * x) / 800, y + (k * y) / 800]
  })
  const area = (p) =>
    p.reduce((sum, [x, y], i) => {
      const [u, v] = p[(i + 1) % p.length]
      return sum + (x * v - u * y) / 2
    }, 0)
  const unit = sqrt(2000000 / area(shore))
  for (const p of shore) {
    p[0] *= unit
    p[1] *= unit
  }
  const pier = shore.filter(([x, y]) => abs(x) < 5 && y > 0).sort((a, b) => abs(a[0]) - abs(b[0]))[0]
  const routes = [
    [
      [0, 364],
      [0, 423],
      [-12, 506],
      [-7, 571],
      [0, pier[1]],
    ],
    [
      [-423, 0],
      [-495, -10],
      [-560, -92],
      [-559, -207],
      [-488, -307],
      [-472, -413],
      [-415, -491],
      [-352, -482],
      [-301, -410],
      [-244, -382],
      [-117, -424],
      [0, -363],
    ],
    [
      [-495, -10],
      [-562, 73],
      [-662, 111],
      [-707, 200],
      [-657, 262],
      [-553, 294],
      [-476, 383],
      [-397, 430],
      [-283, 444],
      [-165, 501],
      [-12, 506],
    ],
    [
      [-476, 383],
      [-397, 339],
      [-360, 276],
      [-298, 257],
    ],
    [
      [423, 0],
      [487, -4],
      [540, 34],
      [617, 33],
      [684, -40],
      [751, -56],
      [778, 39],
      [743, 136],
      [682, 188],
      [589, 181],
      [500, 245],
      [410, 278],
      [298, 257],
    ],
    [
      [589, 181],
      [565, 281],
      [466, 396],
      [381, 523],
      [231, 560],
      [131, 547],
      [-7, 571],
    ],
    [
      [617, 33],
      [584, -101],
      [616, -211],
      [592, -317],
      [499, -358],
      [417, -323],
      [298, -257],
    ],
    [
      [-415, -491],
      [-309, -552],
      [-134, -534],
      [26, -576],
      [189, -534],
      [272, -445],
      [417, -323],
    ],
  ].map((p) => polyline(p))
  const clamp = (t) => max(0, min(1, t))
  const noise = new Float32Array(65536)
  for (let i = 0; i < noise.length; i++) noise[i] = rand() - 0.5
  function n(x, y, l) {
    x /= l
    y /= l
    let a = floor(x),
      b = floor(y),
      u = x - a,
      v = y - b
    u = u * u * (3 - 2 * u)
    v = v * v * (3 - 2 * v)
    const i = (a & 255) + (b & 255) * 256,
      j = ((a + 1) & 255) + (b & 255) * 256
    return (
      ((1 - u) * noise[i] + u * noise[j]) * (1 - v) +
      v * ((1 - u) * noise[(i + 256) & 65535] + u * noise[(j + 256) & 65535])
    )
  }
  function relief(x, y) {
    const hill = (a, b, w, h) => exp(-(((x - a) / w) ** 2 + ((y - b) / h) ** 2))
    return (
      8 +
      178 * hill(-409, -488, 222, 168) +
      79 * hill(145, -565, 205, 99) +
      48 * hill(-660, 191, 138, 172) +
      57 * hill(623, -269, 160, 145) +
      23 * n(x, y, 149) +
      13 * n(x, y, 62) +
      6 * n(x, y, 22)
    )
  }
  function canopy(x, y) {
    return 0.43 - y / 690 - x / 1110 + 0.78 * n(x, y, 138) + 0.42 * n(x, y, 55) + 0.21 * n(x, y, 22)
  }
  // The terrain baker samples the same survey before any drawing takes place.
  if (!canvas) return { shore, routes, pier, polyline, relief, canopy, n }
  // Distance to the coast, with two chamfer passes from the shoreline.
  function terrain() {
    rect(0, 0, W, H, '#000')
    c.save()
    c.translate(W / 2, H / 2)
    path(shore, '#fff', '#888', 2, true)
    c.restore()
    const pic = c.getImageData(0, 0, W, H),
      data = pic.data,
      N = W * H,
      dist = new Float32Array(N)
    for (let i = 0; i < N; i++) {
      const k = data[4 * i]
      dist[i] = k > 0 && k < 255 ? 0 : 5000
    }
    for (let i = W + 1; i < N; i++)
      dist[i] = min(
        dist[i],
        dist[i - 1] + 1,
        dist[i - W] + 1,
        dist[i - W - 1] + 1.414,
        (dist[i - W + 1] || 0) + 1.414,
      )
    for (let i = N - W - 2; i >= 0; i--)
      dist[i] = min(dist[i], dist[i + 1] + 1, dist[i + W] + 1, dist[i + W + 1] + 1.414, dist[i + W - 1] + 1.414)
    const rows = new Float32Array(W)
    let prev = 0
    for (let i = 0; i < N; i++) {
      const j = i * 4,
        k = i % W,
        x = k - W / 2,
        y = floor(i / W) - H / 2,
        d = dist[i],
        wave = n(x, y, 61) * 13 + n(x, y, 15) * 6 + n(x, y, 6) * 4
      let r,
        g,
        b,
        s = wave
      if (data[j] < 128) {
        const f = exp(-d / 113),
          surf = exp(-d / 12)
        s += n(x, y, 218) * 13 + n(x, y * 0.3, 10) * 5
        const a = d + wave * 0.36
        if (a < 140 && (abs(a - 13) < 1.45 || abs(a - 32) < 1.3 || abs(a - 60) < 1.18 || abs(a - 97) < 1.25))
          s += 22
        if (d < 3) s += 54
        r = 39 + 61 * f + 98 * surf
        g = 85 + 75 * f + 59 * surf
        b = 102 + 60 * f + 35 * surf
      } else {
        const m = clamp((hypot(x / 443, y / 383) - 1) * 4)
        const h = 20 + (relief(x, y) - 20) * m
        const slope = (h - prev) * 11 + (h - rows[k]) * 14
        prev = h
        rows[k] = h
        const forest = clamp((canopy(x, y) - 0.3) * 2.6) * m
        const sandy = clamp((y - 128) / 222) * clamp((x + 565) / 230)
        const width = 9 + 59 * sandy + wave
        const coast = clamp((width + 9 - d) / 16)
        const rock = clamp((h - 58) / 54 + wave * 0.016)
        s += m * (clamp(d / 45) * max(-45, min(45, slope)) + n(x, y, 125) * 24)
        if (h > 25 && h % 10 < 0.65) s -= 23
        r = 192 - 112 * forest
        g = 184 - 74 * forest
        b = 113 - 37 * forest
        r += (166 - r) * rock
        g += (147 - g) * rock
        b += (116 - b) * rock
        r += (234 - r) * coast
        g += (205 - g) * coast
        b += (147 - b) * coast
        if (d < 6) s -= 19
      }
      data[j] = r + s
      data[j + 1] = g + s
      data[j + 2] = b + s * 0.9
      data[j + 3] = 255
    }
    c.putImageData(pic, 0, 0)
    return dist
  }
  function rock(x, y, s) {
    const a = R(-0.7, 0.7),
      b = R(0.5, 1.1)
    c.save()
    c.translate(x, y)
    c.rotate(a)
    c.scale(s, s * b)
    const p = [
      [-0.99, 0.19],
      [-0.74, -0.46],
      [-0.28, -0.82],
      [0.53, -0.67],
      [0.97, -0.18],
      [0.88, 0.48],
      [0.3, 0.81],
      [-0.55, 0.76],
    ]
    path(p, '#6b5947', '#392f25', 0.08, true)
    path(
      p.slice(0, 5).concat([
        [0.32, 0.45],
        [-0.58, 0.51],
      ]),
      pick(['#aa9270', '#b6a07c', '#938569']),
    )
    path([p[0], p[1], p[2], p[3], [-0.18, -0.42]], '#e7cc9c')
    path(
      [
        [0.15, -0.56],
        [-0.1, 0.13],
        [-0.51, 0.42],
      ],
      null,
      '#625340',
      0.06,
    )
    c.restore()
  }
  function tree(x, y, s, fir) {
    const sun = pick(['#79864a', '#939253', '#617647', '#778a53', '#627d50'])
    c.save()
    c.translate(x, y)
    c.scale(s, s)
    oval(0.31, 0.09, 0.83, 0.33, '#32261054')
    if (fir) {
      const pts = [[0, -2.3]]
      for (let i = 0; i < 4; i++) {
        let v = -1.47 + i * 0.49,
          u = R(0.22, 0.35) + i * 0.082
        pts.push([u, v], [u * 0.47, v - 0.07])
        pts.unshift([-u, v], [-u * 0.47, v - 0.07])
      }
      pts.push([0, 0.12])
      path(pts, '#233f33', '#253226', 0.091, true)
      path(
        pts.slice(0, 9).concat([
          [0.04, -0.6],
          [0, -0.18],
        ]),
        sun,
      )
      path(
        [
          [0, -2.26],
          [-0.2, -1.54],
          [-0.05, -1.71],
        ],
        '#c1b76f',
      )
    } else {
      const pts = []
      for (let i = 0; i < 14; i++) {
        const a = (tau * i) / 14,
          r = R(0.58, 0.91)
        pts.push([r * cos(a), r * sin(a) - 0.68])
      }
      path(pts, '#3b5030', '#30412e', 0.1, true)
      path(pts.slice(5).concat([pts[0], [-0.08, -0.79]]), sun)
      path(pts.slice(7, 12), null, '#b8b671', 0.13)
    }
    c.restore()
  }
  function landscape(dist) {
    path(shore, null, ink, 2.5, true)
    for (let i = 0; i < 5200; i++) {
      const x = R(-1060, 1060),
        y = R(-924, 924),
        a = dist[round(x) + 1080 + (round(y) + 950) * W]
      if (hypot(x, y) < 610 || a > 92) continue
      path(
        [
          [x, y],
          [x + R(1, 11), y + R(-2, 2)],
        ],
        null,
        '#f1e1ba66',
        R(0.45, 1.6),
      )
    }
    for (let i = 0; i < shore.length; i++) {
      const [x, y] = shore[i]
      if (y > 193 && x > -537) continue
      if (rand() < 0.62) rock(x + R(-18, 10), y + R(-14, 15), R(2, 11))
      if (rand() < 0.05)
        for (let j = 0; j < 9; j++) rock(x * 1.054 + R(-21, 21), y * 1.054 + R(-24, 24), R(2, 11))
    }
    c.save()
    path(shore, null, null, 0, true)
    c.clip()
    for (let i = 0; i < 12500; i++) {
      const x = R(-913, 913),
        y = R(-755, 740)
      path(
        [
          [x - 1.6, y - 3.4],
          [x, y],
          [x + 2.9, y - 2.5],
        ],
        null,
        pick(['#594b2845', '#eee09a7a', '#6b613564']),
        1.1,
      )
    }
    for (let i = 0; i < 370; i++) {
      const x = R(-726, 714),
        y = R(-690, 590)
      if (hypot(x / 460, y / 380) < 1.05 || relief(x, y) < 42) continue
      for (let j = 0; j < 14; j++) rock(x + R(-32, 34), y + R(-13, 11), R(2, 13))
    }
    for (let j = 0; j < 3; j++)
      for (let i = 0; i < routes.length; i++)
        path(
          routes[i],
          null,
          ['#534128', '#e8ce90', '#c3a368'][j],
          [22, 17, 2][j] * (i === 0 ? 1.35 : i === 1 || i === 4 ? 0.77 : 0.48),
        )
    // Isolated copses and rocks interrupt the grassland beyond the apron.
    for (const [u, v] of [
      [492, 152],
      [370, 413],
      [261, 405],
      [689, -158],
      [675, 259],
      [808, 121],
      [-176, 602],
      [-405, 502],
      [-284, 354],
      [529, -232],
      [117, 563],
    ]) {
      for (let j = 0; j < 14; j++) {
        const x = u + R(-36, 36),
          y = v + R(-19, 19)
        if (!routes.some((p) => p.some(([a, b]) => hypot(a - x, b - y) < 16))) {
          if (j % 4 === 0) rock(x, y, R(2, 7))
          else tree(x, y, R(6, 11), false)
        }
      }
    }
    const trees = []
    for (let i = 0; i < 24500; i++) {
      const x = R(-890, 890),
        y = R(-745, 716),
        f = canopy(x, y)
      if (hypot(x / 445, y / 383) < 1.02 || f < 0.28 + rand() * 0.7 || relief(x, y) > 99) continue
      if (dist[round(x) + 1080 + (round(y) + 950) * W] < 27 + (y > 280 ? 56 : 0)) continue
      if (
        routes.some((line, j) =>
          line.some(([u, v]) => abs(x - u) < (j === 0 ? 28 : 16) && abs(y - v) < (j === 0 ? 28 : 16)),
        )
      )
        continue
      trees.push([x, y, R(5, 12), rand() < (y < 0 ? 0.83 : 0.34)])
    }
    trees.sort((a, b) => a[1] - b[1]).forEach((t) => tree(...t))
    c.restore()
    c.save()
    c.translate(0, pier[1] - 26)
    for (const [x, y, w, h] of [
      [-10, 0, 20, 128],
      [-56, 106, 112, 22],
      [-50, 61, 41, 11],
      [10, 42, 32, 12],
    ]) {
      rect(x + 4, y + 4, w, h, '#1c302b8c')
      rect(x, y, w, h, ink)
      rect(x + 2, y + 2, w - 4, h - 4, '#c69258')
      for (let d = 4; d < max(w, h); d += 3.3)
        rect(x + (w > h ? d : 0), y + (w > h ? 0 : d), w > h ? 0.88 : w, w > h ? h : 0.88, '#6e4c32')
      for (const i of [x, x + w]) for (const j of [y, y + h]) oval(i, j, 3, 3, gold, ink, 2)
    }
    for (const [x, y] of [
      [-33, 88],
      [43, 76],
      [75, 150],
    ]) {
      c.save()
      c.translate(x, y)
      c.rotate(R(-0.28, 0.3))
      path(
        [
          [0, -24],
          [8, -10],
          [7, 16],
          [0, 24],
          [-7, 16],
          [-8, -10],
        ],
        '#976434',
        ink,
        2,
        true,
      )
      path(
        [
          [-4, -14],
          [5, -10],
          [10, 13],
          [-7, 9],
        ],
        paper,
        ink,
        1.3,
        true,
      )
      c.restore()
    }
    c.restore()
  }
  const E = (r, t) => [(256 + r) * cos(t), (192 + r) * sin(t)]
  function ring(r, fill, stroke, w = 1) {
    oval(0, 0, 256 + r, 192 + r, fill, stroke, w)
  }
  function band(r, s, a, b, fill, line, w = 0.5) {
    const points = []
    for (let i = 0; i <= 5; i++) {
      const t = a + ((b - a) * i) / 5
      points.push(E(r, t))
      points.unshift(E(s, t))
    }
    path(points, fill, line, w, true)
  }
  function bowl() {
    ring(175, '#887453', ink, 1.8)
    ring(172, '#dcc28d', '#f2dfb3', 2)
    ring(157, '#bea576', '#88663f', 1.5)
    for (let i = 0; i < 288; i++) {
      const a = (tau * i) / 288
      path([E(128, a), E(157, a)], null, '#62442177', 0.68)
    }
    for (let i = 0; i < 8; i++) band(128, 179, (tau * i) / 8 - 0.032, (tau * i) / 8 + 0.032, '#dfc48c')
    oval(7, 13, 385, 321, '#5835138c')
    ring(128, '#ab845b', ink, 2.5)
    for (let i = 0; i < 192; i++) {
      const a = (tau * i) / 192
      band(109, 127, a, a + tau / 192, pick(['#d3ad79', '#ebcd92', '#c99b68']), ink, 0.86)
      band(113, 122, a + 0.005, a + 0.027, '#65412f', ink, 0.7)
      band(114, 119, a + 0.006, a + 0.025, '#382822')
      band(122, 127, a, a + 0.004, '#ffeecc')
    }
    ring(108, '#735340', ink, 1.7)
    for (let tier = 2; tier >= 0; tier--) {
      const r = 8 + tier * 36
      ring(r + 28, '#bd9869', '#3c2e22', 1.5)
      for (let j = 0; j < 48; j++) {
        let a = (j * tau) / 48,
          b = ((j + 1) * tau) / 48
        band(r, r + 28, a, b, pick(['#9e6945', '#aa815c', '#956449', '#af835b', '#a6794c']))
        for (let k = 0; k < 32; k++) band(r + 0.875 * k, r + 0.875 * k + 0.44, a, b, '#4a3024ba')
        if (plate)
          for (let k = 0; k < 310; k++) {
            const [x, y] = E(r + R(1, 27), R(a + 0.009, b - 0.009))
            rect(x, y, 0.95, 0.98, pick(['#eecb92', '#61412b', '#392b23', '#c49056', '#e2b586']))
          }
        band(r, r + 28, a - 0.007, a + 0.007, '#efd69a', ink, 0.74)
        band(r + 22, r + 28, a + 0.05, a + 0.079, '#422b1f', paper, 0.8)
      }
      ring(r, null, '#473023', 1.5)
      ring(r - 1, null, '#f8e3ac', 0.91)
      if (tier < 2) {
        ring(r + 35, null, '#e7c58b', 5)
        ring(r + 31, null, '#7e5c40', 1.5)
      }
    }
    // Canvas is hung only over alternate upper bays, with a scalloped valance.
    for (let j = 0; j < 48; j++) {
      const a = (j * tau) / 48
      if (j % 2 === 0)
        for (let k = 0; k < 8; k++) {
          const t = a + 0.011 + k * 0.0136
          band(90 + 1.4 * cos(k * 0.9), 108, t, t + 0.0136, k % 2 ? '#e4ab4b' : '#f2c771', '#764a27', 0.45)
        }
      if (j % 3 === 0) {
        const t = a + 0.061
        path(
          [E(119, t - 0.013), E(119, t + 0.013), E(99, t + 0.013), E(96, t), E(99, t - 0.013)],
          red,
          '#efbf62',
          0.9,
          true,
        )
        oval(...E(108, t), 1.9, 2.6, gold)
      }
    }
    ring(8, '#debf89', ink, 1)
    ring(3, '#6a492f', '#ffdf9d', 1)
    ring(0, '#dfb16f', deep, 1)
    c.save()
    c.clip()
    for (let i = 0; i < 5300; i++) {
      const x = R(-256, 256),
        y = R(-192, 192)
      rect(x, y, R(0.4, 3), R(0.15, 0.9), rand() < 0.5 ? '#6c3b1735' : '#fbe1ac79')
    }
    for (let i = 0; i < 87; i++) {
      let a = R(0, tau),
        r = R(20, 191)
      c.beginPath()
      c.ellipse(0, 0, r * 1.33, r, 0, a, a + R(0.21, 1.8))
      c.strokeStyle = '#85553042'
      c.lineWidth = R(0.22, 0.94)
      c.stroke()
    }
    oval(13, 17, 253, 190, null, '#61351952', 13)
    for (let i = 0; i < 116; i++) {
      const a = (i * tau) / 116
      path([E(0, a), [E(0, a)[0] + 18, E(0, a)[1] + 29]], null, '#53362154', 2.4)
    }
    c.restore()
    for (let j = 0; j < 8; j++) {
      const a = (j * tau) / 8
      for (const [r, w] of [
        [4, 17],
        [125, 24],
      ]) {
        const [x, y] = E(r, a)
        c.save()
        c.translate(x, y)
        c.rotate(a)
        rect(-5, -w / 2, 12, w, ink)
        rect(-4, -w / 2 + 2, 9, w - 4, '#34261f')
        for (let k of [-1, 1]) {
          rect(-6, (k * w) / 2 - 2, 14, 4, ink)
          rect(-5, (k * w) / 2 - 1, 12, 2, '#f6d491')
        }
        c.restore()
      }
    }
  }
  function compass(x, y) {
    c.save()
    c.translate(x, y)
    for (const r of [47, 51, 63]) oval(0, 0, r, r, null, paper, 1.6)
    for (let i = 0; i < 32; i++) {
      c.rotate(tau / 32)
      path(
        [
          [0, -51],
          [0, -61],
        ],
        null,
        paper,
        i % 4 ? 1 : 3,
      )
    }
    for (let i = 0; i < 8; i++) {
      c.rotate(tau / 8)
      const h = i % 2 ? 85 : 44
      path(
        [
          [0, -h],
          [-12, -14],
          [0, 0],
          [12, -14],
        ],
        i % 2 ? paper : gold,
        deep,
        1.5,
        true,
      )
      path(
        [
          [0, -h],
          [0, 0],
          [12, -14],
        ],
        deep,
      )
    }
    oval(0, 0, 9, 9, red, paper, 3)
    word('N', 0, -113, body, paper, 'bold')
    c.restore()
  }
  function ruler(x, y, length, label, color) {
    const seg = length / 4
    for (let i = 0; i < 4; i++) rect(x + i * seg, y, seg, 13, i % 2 ? '#463628' : paper)
    path(
      [
        [x, y],
        [x + length, y],
        [x + length, y + 13],
        [x, y + 13],
      ],
      null,
      color,
      2,
      true,
    )
    word('0', x, y - 34, body, color)
    word(label, x + length, y - 34, body, color)
  }
  function caption(t, x, y, h = body) {
    c.font = 'italic ' + h + 'px Georgia,serif'
    const width = c.measureText(t).width / 2 + 22
    c.save()
    c.translate(x, y)
    path(
      [
        [-width - 9, 0],
        [-width, -h * 0.68],
        [width, -h * 0.68],
        [width + 9, 0],
        [width, h * 0.68],
        [-width, h * 0.68],
      ],
      '#f6e5bdec',
      '#584229',
      2,
      true,
    )
    word(t, 0, 2, h, ink, 'italic')
    c.restore()
  }
  function island() {
    const dist = terrain()
    c.save()
    c.translate(1080, 950)
    landscape(dist)
    bowl()
    compass(868, -688)
    ruler(-930, 799, 400, '400 m', paper)
    word('Crown Isle', -989, -823, small ? 88 : 85, paper, '', 'left')
    word('2.00 km²', -983, small ? -711 : -738, body, gold, '', 'left')
    caption('Crown Forest', -68, -529)
    caption(small ? 'Woods' : 'West Wood', -620, 166)
    caption(small ? 'Meadow' : 'East Meadow', 611, 82)
    caption(small ? 'Beach' : 'Crescent Beach', 390, 619)
    if (!small) {
      caption('North Bluff', -431, -574)
      path(
        [
          [-431, -545],
          [-415, -503],
        ],
        null,
        ink,
        3,
      )
      oval(-415, -491, 9, 9, red, paper, 3)
      caption('South Meadow', -245, 530)
      caption('Landing', 0, 818)
      word('THE  GREAT', 0, -43, 33, ink)
      word('ARENA', 0, 9, 55, ink, 'bold')
      word('768 × 640 m', 0, 70, 35, ink, 'italic')
    } else word('Arena', 0, 0, body, ink, 'bold')
    c.restore()
  }
  function dim(x, y, X, Y, label, h = body, col = ink) {
    c.save()
    c.translate(x, y)
    c.rotate(Math.atan2(Y - y, X - x))
    const L = hypot(X - x, Y - y)
    c.font = h + 'px Georgia,serif'
    const text = c.measureText(label).width
    for (let i of [0, L]) {
      path(
        [
          [i, -13],
          [i, 13],
        ],
        null,
        col,
        2.4,
      )
      const d = i === 0 ? 1 : -1
      path(
        [
          [i, 0],
          [i + d * 18, 5],
          [i + d * 18, -5],
        ],
        col,
      )
      if (L > text + 65)
        path(
          [
            [i, 0],
            [L / 2 - d * (text * 0.5 + 16), 0],
          ],
          null,
          col,
          2,
        )
    }
    word(label, L / 2, 0, h, col)
    c.restore()
  }
  function detail() {
    rect(0, 0, W, H, '#f0dfb9')
    for (let x = 40; x < W; x += 100)
      path(
        [
          [x, 0],
          [x, H],
        ],
        null,
        '#976b4822',
        1.3,
      )
    for (let y = 50; y < H; y += 100)
      path(
        [
          [0, y],
          [W, y],
        ],
        null,
        '#976b4822',
        1.3,
      )
    c.save()
    c.translate(1080, 950)
    c.scale(2.15, 2.15)
    bowl()
    c.restore()
    c.save()
    c.translate(1080, 950)
    rect(-1080, -950, 2160, 156, '#f0dfb9')
    rect(-1080, 794, 2160, 156, '#f0dfb9')
    const dx = 384 * 2.15,
      dy = 320 * 2.15
    for (let i of [-1, 1]) {
      path(
        [
          [dx * i, -852],
          [dx * i, -141],
        ],
        null,
        '#58412392',
        2,
      )
      path(
        [
          [-952, dy * i],
          [-384, dy * i],
        ],
        null,
        '#58412392',
        2,
      )
    }
    dim(-dx, -853, dx, -853, '768 m', body * 1.16)
    dim(-961, dy, -961, -dy, '640 m', body * 1.16)
    dim(-550, 0, 550, 0, '512 m', body * 1.17)
    // Offset the minor-axis dimension so both spans remain legible.
    path(
      [
        [305, -413],
        [305, 413],
      ],
      null,
      ink,
      2,
    )
    for (const sign of [-1, 1]) {
      path(
        [
          [305, 413 * sign],
          [299, 395 * sign],
          [311, 395 * sign],
        ],
        ink,
      )
    }
    c.save()
    c.translate(305, -164)
    c.rotate(-Math.PI / 2)
    rect(-body * 1.86, -body * 0.68, body * 3.72, body * 1.36, '#dfb16f')
    word('384 m', 0, 0, body * 1.07)
    c.restore()
    for (let i of [-1, 1])
      path(
        [
          [0, i * 413],
          [305, i * 413],
        ],
        null,
        ink,
        1.8,
      )

    word('Open sand', -26, -148, body * 1.21, ink, 'italic')
    if (!small) {
      word('15.44 hectares', -21, 114, body * 1.08)
      word('8 floor gates', -21, 178, body)
      word('48 radial aisles', -21, 232, body)
      word('North gate', 0, -762, body * 0.91, ink, 'italic')
      ruler(645, 882, 215, '100 m', ink)
    }
    word('South gate', 0, 863, body * 1.12, ink, 'italic')
    c.restore()
  }
  function section() {
    rect(0, 0, W, H, '#f0dfb9')
    const U = 12.45,
      X = 170,
      Y = 1326
    const q = (x, y) => [X + x * U, Y - y * U]
    const segment = (p, f, l, w) =>
      path(
        p.map(([x, y]) => q(x, y)),
        f,
        l,
        w,
        true,
      )
    function block(x, y, w, h, a, b = ink) {
      const [u, v] = q(x, y + h)
      rect(u, v, w * U, h * U, a)
      if (b) {
        c.strokeStyle = b
        c.lineWidth = 1.35
        c.strokeRect(u, v, w * U, h * U)
      }
    }
    function arch(x, y, w, h) {
      const r = w / 2
      block(x - w * 0.5, y, w, h - r, '#503b2f', null)
      const [u, v] = q(x, y + h - r)
      c.beginPath()
      c.arc(u, v, r * U, Math.PI, 2 * Math.PI)
      c.fillStyle = '#503b2f'
      c.fill()
      c.strokeStyle = '#eac389'
      c.lineWidth = 8
      c.stroke()
      for (let i = 0; i <= 10; i++) {
        const t = (Math.PI * i) / 10
        path(
          [
            [u - r * U * cos(t), v - r * U * sin(t)],
            [u - (r + 0.6) * U * cos(t), v - (r + 0.6) * U * sin(t)],
          ],
          null,
          ink,
          1.5,
        )
      }
      block(x - r + 0.1, y, r * 0.24, h - r, '#352820', null)
      block(x - r - 0.42, y + h - r - 0.39, 0.94, 0.62, '#eacd91')
      block(x + r - 0.52, y + h - r - 0.39, 0.94, 0.62, '#eacd91')
    }
    function person(x, y, stand = true) {
      const h = stand ? 1.8 : 1.28
      const [u, v] = q(x, y + h - 0.18)
      oval(u, v, 2.45, 2.64, deep)
      block(x - 0.23, y + h - 1, 0.46, 0.72, pick([red, deep, '#705037', '#464340']), null)
      path([q(x, y + h - 0.93), q(x - (stand ? 0 : 0.42), y + 0.52), q(x - 0.49, y)], null, ink, 2.6)
      if (stand) path([q(x, y + 0.9), q(x + 0.25, y)], null, ink, 2.6)
    }
    for (let i = 0; i < 16; i++)
      path(
        [
          [60, Y - i * 5 * U],
          [1860, Y - i * 5 * U],
        ],
        null,
        '#a67f5050',
        1.6,
      )
    word('West stand', 112, 126, small ? 89 : 80, ink, '', 'left')
    if (!small)
      word('RADIAL SECTION    /    SAND TO OUTER WALL', 117, 225, 32, red, '', 'left', 'Arial,sans-serif')
    segment(
      [
        [0, 0],
        [0, 6],
        [8, 6],
        [36, 21],
        [44, 21],
        [72, 36],
        [80, 36],
        [108, 51],
        [128, 51],
        [128, 0],
      ],
      '#b48e65',
      ink,
      4,
    )
    for (let i = 0; i < 17; i++) {
      const u = max(1, (i * 3 - 1) * 2.4)
      path([q(u, i * 3), q(128, i * 3)], null, '#5f352045', 1.35)
      for (let j = u + R(1, 9); j < 128; j += R(5, 9))
        path([q(j, i * 3), q(j, i * 3 + 3)], null, '#5f352045', 1)
    }
    for (let i = 0; i < 4; i++)
      for (let j = 0; j < 14; j++) {
        const x = 9.5 + j * 8.4,
          y = 1.1 + i * 10.8
        if (y + 11 < 4.2 + (x - 3) * 0.42) arch(x, y, 5.9, 9.4)
      }
    block(-11, -1, 152, 1.2, '#8a6441')
    block(-11, 0, 11, 0.42, '#deb169', null)
    block(0, 0, 1.7, 6, '#e2bb85')
    block(-0.4, 5.64, 2.55, 0.54, '#f9dfa7')
    for (let i = 0; i < 3; i++) {
      let x = 8 + i * 36,
        y = 6 + i * 15
      for (let j = 0; j < 32; j++) {
        const u = x + 0.875 * j,
          v = y + (15 * (j + 1)) / 32
        block(u, v - 1, 0.875, 1, '#e6c285')
        if (rand() > 0.1) person(u + 0.54, v, false)
      }
      block(x - 8, y - 1, 8, 1, '#ecd29f')
      person(x - 4, y)
      if (i > 0) {
        const u = x - 1,
          v = y + 6.35
        block(u - 0.14, y, 0.28, 6.7, '#6d4c30')
        segment(
          [
            [u + 0.3, v + 0.4],
            [u - 10, v - 1.6],
            [u - 10, v - 2.2],
            [u + 0.3, v - 0.25],
          ],
          '#df9c3c',
          ink,
          2,
        )
        segment(
          [
            [u, v],
            [u - 1.4, v - 0.3],
            [u - 1.4, v - 5.8],
            [u - 0.75, v - 5.1],
            [u, v - 5.6],
          ],
          red,
          ink,
          1,
        )
      }
    }
    block(108, 51, 20, 20, '#cfa776')
    for (let i = 0; i < 2; i++) {
      for (let j = 0; j < 2; j++) arch(113 + j * 10, 52 + i * 9.5, 7.4, 8.45)
      block(107.5, 51 + i * 9.5, 21, 0.9, '#f3d59c')
    }
    block(107.5, 70.3, 21, 1.7, '#eed4a1')
    for (let j = 0; j < 4; j++) block(108 + j * 6, 71.1, 1, 1, '#c8a066')
    segment(
      [
        [109, 70],
        [96, 67],
        [96, 66.2],
        [109, 69.2],
      ],
      '#d99731',
      ink,
      2,
    )
    segment(
      [
        [108, 69.4],
        [108, 60.6],
        [106, 61.3],
        [104, 60.3],
        [104, 68.6],
      ],
      red,
      ink,
      2,
    )
    oval(...q(106, 65), 10, 16, gold)
    person(-5, 0.42)
    person(133, 0.2)
    dim(1954, Y, 1954, Y - 72 * U, '72 m', body * 1.2)
    dim(X, 1441, X + 128 * U, 1441, '128 m', body * 1.2)
    const lines = [
      ['Lower tier', 17, 25],
      ['Middle tier', 51, 40],
      ['Upper tier', 87, 55],
      ['Twin arcades', 117, 78],
    ]
    for (const [label, x, y] of lines) {
      const [u, v] = q(x, y)
      word(label, u, v, small ? body * 0.88 : body * 1.07, ink, 'italic')
      path(
        [
          [u, v + body * 0.7],
          [u, v + body * 1.23],
        ],
        null,
        ink,
        2,
      )
    }
    if (!small) {
      word('1.8 m', 96, 1215, body, ink, 'italic')
      path(
        [
          [96, 1244],
          [108, 1287],
        ],
        null,
        ink,
        2,
      )
      word('96 rows in three tiers', 1080, 1616, body * 1.48, ink)
      word('6 m podium     /     15 m rise per tier     /     21 m arcaded crown', 1080, 1711, body * 1.05, red)
    } else word('96 rows in three tiers', 1080, 1655, body, ink)
  }
  if (plate === 0) island()
  if (plate === 1) detail()
  if (plate === 2) section()
  const pixels = c.getImageData(0, 0, W, H),
    buf = pixels.data
  for (let i = 0; i < buf.length; i += 4) {
    const grain = 13 * (rand() + rand() - 1)
    for (let j = 0; j < 3; j++) buf[i + j] = buf[i + j] * (night ? 0.88 : 1) + grain
  }
  c.putImageData(pixels, 0, 0)
  return { landArea: area(shore), shore, routes, bluffHeight: relief(-415, -491) }
}

if (typeof module !== 'undefined') module.exports = arenaSurvey

// Print full-resolution copies for reviews outside the game.
if (typeof module !== 'undefined' && require.main === module) {
  const { createCanvas } = require('@napi-rs/canvas')
  const fs = require('node:fs')
  const folder = 'screenshots/arena'
  fs.mkdirSync(folder, { recursive: true })
  for (const [i, name] of ['island', 'arena', 'section'].entries()) {
    const target = createCanvas(2160, 1900)
    const plan = arenaSurvey(target, i, 736, false)
    if (Math.abs(plan.landArea - 2000000) > 0.1) throw Error('Area mismatch')
    if (i === 0) {
      const { shore, routes } = plan
      const bounds = [0, 1].map((axis) => {
        const v = shore.map((p) => p[axis])
        return Math.round(Math.max(...v) - Math.min(...v))
      })
      console.log('Island spans in metres', bounds, 'Bluff elevation', Math.round(plan.bluffHeight))
      for (const route of routes)
        for (const [x, z] of route) {
          if (Math.hypot(x / 384, z / 320) < 1) throw Error('Surface road crosses seating')
        }
    }
    fs.writeFileSync(folder + '/' + name + '.png', target.toBuffer('image/png'))
  }
}
