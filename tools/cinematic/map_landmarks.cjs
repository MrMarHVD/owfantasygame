// Run with Node and @napi-rs/canvas 1.2.1. Keep this sheet in landmark_icons.gd order.
const { createCanvas, Path2D } = require('@napi-rs/canvas'),
  fs = require('fs')
let c,
  seed = 9262384,
  rand = () =>
    (seed = (Math.imul(1664525, seed) + 1013904223) >>> 0) / 4294967296
let black = '#251f17',
  bronze = '#8c6540',
  ivory = '#fff2bf',
  grey = '#b79464',
  rock = '#6a523a',
  wall = '#eec78d',
  roof = '#395370',
  blue = '#7294aa',
  gold = '#f0ad35',
  jade = '#5f733c'
function path(d, fill, s = black, w = 2) {
  let p = new Path2D(d)
  if (fill) {
    c.fillStyle = fill
    c.fill(p)
  }
  if (s) {
    c.lineWidth = w
    c.strokeStyle = s
    c.stroke(p)
  }
}
function line(d, s = black, w = 1.25) {
  path(d, null, s, w)
}
function rect(x, y, w, h, f, stroke = black, b = 2) {
  path('M' + x + ' ' + y + 'h' + w + 'v' + h + 'h' + -w + 'Z', f, stroke, b)
}
function circ(x, y, r, f, s = black, w = 2) {
  c.beginPath()
  c.arc(x, y, r, 0, 6.29)
  c.fillStyle = f
  c.fill()
  if (s) {
    c.strokeStyle = s
    c.lineWidth = w
    c.stroke()
  }
}
function grass(x, y, s = 1) {
  c.save()
  c.translate(x, y)
  c.scale(s, s)
  path(
    'M-14 0l-4 -8 7 4 -4 -9 9 5 0 -13 5 10 6 -7 -1 11 10 -6 -3 7 7 -1 -8 7Z',
    jade,
  )
  line('M-7 -3l-3 -5M-3 -4l-1 -9M3 -3l4 -5', '#d0be60', 1.8)
  c.restore()
}
function ground() {
  path(
    'M5 83L17 78 33 78 57 74 86 77 94 84 86 88 68 89 54 93 31 91 14 87Z',
    rock,
    black,
    2.5,
  )
  path('M8 82L28 77 61 78 84 82 65 85 43 88 26 86Z', grey, null)
  line('M8 85l13 2M24 84l8 1M63 84l9 -1M72 87l15 -3M31 89l14 1')
}
function rocks(x, y) {
  c.save()
  c.translate(x, y)
  path('M-11 2l5 -7 6 -2 7 3 5 7 -13 1Z', rock)
  path('M-10 2l4 -6 6 -2 2 4 -3 5Z', wall, black, 1)
  line('M2 -3l7 5M-6 2l4 -5')
  c.restore()
}
function masonry(x, y, w, h) {
  rect(x, y, w, h, wall)
  rect(x + w * 0.66, y, w * 0.34, h, grey, null)
  for (let i = 0; i < h; i += 5) {
    let j = i % 2 ? 6 : 1
    line('M' + x + ' ' + (y + i) + 'h' + w, bronze, 0.7)
    for (; j < w; j += 11)
      line(
        'M' + (x + j) + ' ' + (y + i) + 'v' + Math.min(h - i, 5),
        bronze,
        0.7,
      )
  }
  line(
    'M' + (x + 1) + ' ' + (y + h - 1) + 'V' + (y + 1) + 'h' + (w - 2),
    ivory,
    1.6,
  )
  rect(x, y, w, h, null, black, 2.3)
}
function ruin() {
  ground()
  masonry(12, 54, 17, 29)
  masonry(78, 47, 11, 34)
  path('M8 54v-7l4 -3 4 4 7 -2 8 8Z', wall)
  path('M77 48l2 -16 7 -2 5 17Z', wall)
  masonry(24, 29, 17, 54)
  masonry(61, 34, 15, 49)
  path('M22 34L23 21 26 20 30 12 37 15 41 11 47 18 39 25 40 34Z', wall)
  path('M60 37l1 -9 4 -2 1 -7 8 2 4 16Z', grey)
  path('M19 59Q19 19 52 20L60 24 56 29 62 36 55 40 Q38 33 38 59Z', wall)
  path('M63 59Q64 43 56 40L62 36 58 28 63 24Q81 31 81 59Z', grey)
  line('M22 53Q22 25 50 23', ivory, 3)
  line(
    'M37 53L20 49M40 43L24 36M45 39L37 24M67 30L61 41M76 42L64 47M79 52L64 54M33 27L32 19',
  )
  for (let x of [20, 59]) {
    rect(x, 54, 22, 6, wall)
    rect(x, 77, 22, 6, wall)
  }
  grass(21, 84, 0.7)
  grass(73, 47, 0.53)
  line('M73 42l-6 9 4 8 -7 11', jade, 4)
  rocks(52, 84)
  rocks(81, 82)
}
function cave(den) {
  ground()
  path(
    'M7 78L9 62 16 53 19 43 25 42 27 30 35 27 41 18 56 15 63 22 73 25 76 36 85 40 89 55 94 64 92 82 76 83 24 83Z',
    rock,
    black,
    3,
  )
  path(
    'M9 73L12 60 18 52 23 41 28 41 29 32 36 29 43 19 54 17 46 35 29 51 26 65 17 69Z',
    wall,
  )
  path(
    'M34 42L41 30 50 26 56 17 62 26 71 28 72 35 77 39 64 40 56 36 44 37Z',
    grey,
  )
  path('M11 79L16 66 21 64 26 51 34 47 32 65 27 66 24 80Z', grey)
  path(
    'M22 82L24 66 29 61 31 47 39 46 45 39 54 36 62 41 69 42 70 52 77 59 80 81Z',
    black,
  )
  path(
    'M30 81L37 57 44 51 45 58 50 45 54 52 62 47 68 58 67 64 73 81Z',
    den ? '#54336e' : '#090d0c',
    null,
  )
  path('M35 84L40 76 59 74 71 83 48 86Z', den ? '#d4b2ea' : '#876847', null)
  line(
    'M42 21l-3 10 -6 5M55 19l3 11 12 5 6 9 3 9M23 45l7 -3M80 45l3 14 -1 5 4 9M11 61l7 -4M18 70l6 -4M66 32l-5 -3M78 57l1 9M42 40l-4 1',
  )
  grass(19, 47, 0.5)
  grass(77, 48, 0.46)
  grass(14, 78, 0.65)
  rocks(81, 78)
  rocks(28, 81)
  if (den) {
    c.shadowColor = '#bd5bff'
    c.shadowBlur = 15
    path('M49 20L61 48 49 72 37 48Z', '#ae68db', '#291435', 3)
    path('M49 27L49 62 42 47Z', '#fff1ff', null)
    line('M25 75l4 -17 5 16M73 73l2 -13 4 14', '#d794f3', 3)
    c.shadowBlur = 0
  }
}
function flag(x, y) {
  line('M' + x + ' ' + y + 'v20', black, 2.6)
  c.save()
  c.translate(x, y)
  path('M0 0Q8 -4 15 0L23 -1 18 5 23 9Q13 12 9 9L0 9Z', '#a64528', black, 1.5)
  line('M2 1l8 0', ivory)
  c.restore()
}
function house(x, y, s) {
  c.save()
  c.translate(x, y)
  c.scale(s, s)
  masonry(-15, -28, 34, 28)
  path('M-15 -27L1 -49 19 -27Z', ivory)
  path('M-23 -25L0 -53 18 -51 37 -24 20 -23 -1 -45 -16 -25Z', roof)
  path('M0 -52L-23 -25 -17 -25 1 -46Z', blue)
  line('M3 -49l18 23 12 -1M10 -46l14 18M17 -47l12 18', blue, 1.6)
  rect(19, -23, 12, 23, bronze)
  rect(-3, -16, 8, 16, black)
  rect(-2, -34, 5, 6, black)
  rect(-12, -19, 4, 6, roof)
  rect(10, -19, 4, 6, roof)
  rect(23, -17, 4, 6, black)
  c.restore()
}
function tower(x, y, s, banner = true) {
  c.save()
  c.translate(x, y)
  c.scale(s, s)
  if (banner) flag(0, -81)
  masonry(-16, -50, 32, 50)
  rect(-19, -5, 38, 6, grey)
  path('M-22 -55H22L17 -42H-17Z', bronze)
  path('M-23 -54v-13h9v6h9v-6h10v6h9v-6h9v13Z', wall)
  line('M-20 -59h40', ivory, 2)
  for (let xx of [-11, 0, 11]) {
    rect(xx - 2, -50, 4, 6, black)
    rect(xx - 2, -35, 4, 8, black)
  }
  path('M-5 -2V-15Q0 -24 5 -15V-2Z', black)
  line('M-8 -6V-15Q0 -28 8 -15V-6', ivory, 1.8)
  c.restore()
}
function gate() {
  ground()
  masonry(27, 42, 46, 37)
  path('M33 83V64Q50 36 67 64V83Z', black)
  path('M41 82V67Q50 54 59 67V82Z', bronze)
  line('M35 65Q50 40 65 65', ivory, 3)
  tower(21, 80, 0.7)
  tower(79, 80, 0.7)
  circ(50, 44, 7, gold)
  circ(50, 44, 3, ivory)
  grass(20, 83, 0.52)
  grass(81, 81, 0.54)
}
function shrine() {
  ground()
  masonry(27, 33, 48, 47)
  path('M28 33Q49 -9 74 33Z', wall)
  path('M35 78V43Q50 10 67 43V78Z', '#172735')
  masonry(23, 37, 9, 43)
  masonry(70, 37, 9, 43)
  rect(21, 74, 60, 5, wall)
  rect(16, 80, 71, 5, grey)
  for (let i = 0; i < 12; i++) {
    c.save()
    c.translate(50, 39)
    c.rotate((i * Math.PI) / 6)
    path('M-5 -8L0 -27 5 -8Z', gold, black, 1.5)
    c.restore()
  }
  circ(50, 39, 14, ivory)
  circ(50, 39, 9, gold)
  rect(44, 63, 14, 10, grey)
  rect(39, 60, 24, 5, wall)
  grass(18, 82, 0.53)
  grass(76, 83, 0.53)
}
function town() {
  ground()
  tower(43, 65, 0.69)
  house(26, 77, 0.81)
  house(68, 76, 0.7)
  house(48, 85, 0.79)
  grass(20, 84, 0.6)
  grass(78, 84, 0.65)
}
function fountain() {
  ground()
  path('M15 65H85L74 82H26Z', wall)
  path('M15 65Q48 42 85 65Q48 84 15 65Z', '#67a6ad')
  rect(43, 32, 14, 35, wall)
  path('M23 32H77L65 47H35Z', wall)
  path('M23 32Q50 16 77 32Q50 46 23 32Z', '#67a6ad')
  for (let side of [-1, 1]) {
    c.save()
    c.translate(50, 30)
    c.scale(side, 1)
    line('M0 0Q9 -35 18 -12M5 4Q31 -3 24 34M7 2Q20 -4 13 36', black, 7)
    line('M0 0Q9 -35 18 -12M5 4Q31 -3 24 34M7 2Q20 -4 13 36', '#91d9e6', 4)
    c.restore()
  }
  grass(18, 83, 0.6)
  grass(77, 84, 0.56)
}
let atlas = createCanvas(8 * 128, 128),
  a = atlas.getContext('2d')
let marks = [
  ruin,
  () => cave(false),
  () => cave(true),
  town,
  shrine,
  () => {
    ground()
    tower(50, 84, 0.92)
    grass(31, 84, 0.65)
    rocks(67, 83)
  },
  gate,
  fountain,
]
for (let [i, draw] of marks.entries()) {
  let art = createCanvas(400, 400)
  c = art.getContext('2d')
  c.scale(4, 4)
  c.lineJoin = 'round'
  c.lineCap = 'round'
  draw()
  let im = c.getImageData(0, 0, 400, 400)
  for (let j = 0; j < im.data.length; j += 4) {
    let d = (rand() - 0.5) * 28
    for (let k = 0; k < 3; k++) im.data[j + k] += d
  }
  c.putImageData(im, 0, 0)
  let plate = createCanvas(448, 448),
    p = plate.getContext('2d')
  p.drawImage(art, 24, 24)
  p.globalCompositeOperation = 'source-in'
  p.fillStyle = '#fff4cc'
  p.fillRect(0, 0, 448, 448)
  a.save()
  a.translate(i * 128, 0)
  a.imageSmoothingQuality = 'high'
  for (let j = 0; j < 14; j++)
    a.drawImage(
      plate,
      Math.sin((j * 6.28) / 14) * 2.8,
      Math.cos((j * 6.28) / 14) * 2.8,
      128,
      128,
    )
  a.drawImage(art, 24 / 3.5, 24 / 3.5, 400 / 3.5, 400 / 3.5)
  a.restore()
}
fs.writeFileSync(
  require('node:path').join(
    __dirname,
    '../../assets/textures/map/landmarks.png',
  ),
  atlas.toBuffer('image/png'),
)
