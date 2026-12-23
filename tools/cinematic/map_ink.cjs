// Run with Node and @napi-rs/canvas 1.2.1. This sheet is sampled on the CPU.
// Each row contains eight variants with the same baseline and lighting.
const { createCanvas } = require('@napi-rs/canvas')
const { writeFileSync } = require('node:fs')
const { join } = require('node:path')
const { sin, cos, PI } = Math
const scale = 4
const width = 8 * 192
const peakHeights = [16, 27, 43, 16, 27, 43, 60, 81]
const trees = peakHeights.length * 96
const height = trees + 2 * 24
const canvas = createCanvas(width * scale, height * scale)
const ctx = canvas.getContext('2d')
ctx.scale(scale, scale)
ctx.lineJoin = ctx.lineCap = 'round'
const ink = '#322e23'
let seed = 4614

function random(low, high) {
  seed = (Math.imul(1664525, seed) + 1013904223) >>> 0
  return low + ((high - low) * seed) / 4294967296
}

function path(points, fill, line, weight) {
  ctx.beginPath()
  for (const [x, y] of points) ctx.lineTo(x, y)
  if (fill) {
    ctx.fillStyle = fill
    ctx.fill()
  }
  if (line) {
    ctx.lineWidth = weight
    ctx.strokeStyle = line
    ctx.stroke()
  }
}

function shadow(x, y, w, h) {
  ctx.save()
  ctx.translate(x, y)
  ctx.scale(w, h)
  const wash = ctx.createRadialGradient(0, 0, 0, 0, 0, 1)
  wash.addColorStop(0, '#2518059c')
  wash.addColorStop(1, '#37271100')
  ctx.fillStyle = wash
  ctx.fillRect(-1, -1, 2, 2)
  ctx.restore()
}

function fir(x, y, h, variant) {
  const w = h * random(0.22, 0.32)
  const sunlit = ['#879959', '#9da86a', '#708e5e', '#889358'][variant % 4]
  const tiers = h > 12 ? 4 : 3
  shadow(x + 1, y, w * 1.1, w * 0.5)
  path(
    [
      [x, y],
      [x, y - h],
    ],
    null,
    ink,
    1.25,
  )
  for (const side of [-1, 1]) {
    const branches = [[x, y - h]]
    for (let i = 1; i <= tiers; i++) {
      const t = i / tiers
      const reach = w * side * t * random(0.91, 1.07)
      const row = y - h + 0.85 * h * t
      branches.push([x + reach, row], [x + 0.46 * reach, row - 0.077 * h])
    }
    branches.push([x, y - 0.16 * h])
    path(branches, side < 0 ? sunlit : '#2e4936', ink, 0.85)
  }
}

function peak(x, y, h, snow) {
  const w = Math.min(84, h * random(0.81, 1.24))
  const tip = x + w * random(-0.21, 0.21)
  const phase = random(0, 2 * PI)
  const count = 64
  const weight = Math.max(0.68, h / 89)
  const spine = []
  const faces = [[], []]
  shadow(x + w * 0.2, y - h * 0.09, w * 0.91, h * 0.12)
  for (let i = 0; i <= count; i++) {
    const t = i / count
    const z = y - h + h * t
    const grain = random(-0.009, 0.009) * w * t ** 0.25
    const amplitude = w * Math.min(1, t * 6)
    const ridge = 0.085 * sin(8 * t + phase) + 0.037 * cos(21 * t) - 0.046
    spine.push([tip + amplitude * ridge + grain, z])
    for (const side of [-1, 1]) {
      const rock = 0.053 * sin(13 * t + phase * side) + 0.028 * sin(30 * t + phase)
      const edge = tip + (x - tip) * t + side * (w * t + rock * amplitude)
      faces[(side + 1) / 2].push([edge + grain, z])
    }
  }
  for (const side of [-1, 1]) {
    const face = faces[(side + 1) / 2]
    const wash = ctx.createLinearGradient(0, y - h, 0, y)
    wash.addColorStop(0, side < 0 ? '#e6cf9f' : '#86795e')
    wash.addColorStop(0.63, side < 0 ? '#ccb283' : '#655844')
    wash.addColorStop(1, side < 0 ? '#b6a27300' : '#62533c00')
    path([...face, ...spine.slice().reverse()], wash)
    const point = (i, f) => [face[i][0] + f * (spine[i][0] - face[i][0]), face[i][1]]
    if (snow) {
      const end = Math.floor(snow * count)
      const ice = []
      for (let j = 0; j <= 22; j++) {
        const i = end + Math.floor(random(-4, 5) + sin(0.85 * j) * 2)
        ice.push(point(i, j / 22))
      }
      path(
        [...face.slice(0, end), ...ice, ...spine.slice(0, end).reverse()],
        side < 0 ? '#fff4da' : '#c2bfb0',
      )
    }
    // Follow the rock faces with long irregular grooves, then shorter hatching.
    for (let i = 0; i < h * 0.16; i++) {
      const start = Math.floor(random(2, 46))
      const f = random(0.04, 0.96)
      const line = []
      const end = Math.min(start + random(9, 23), 55)
      for (let j = start; j < end; j++) line.push(point(j, f))
      ctx.globalAlpha = random(0.22, 0.5)
      path(line, null, ink, weight * random(0.55, 1))
    }
    for (let i = 0; i < h * 1.1; i++) {
      const t = random(0.02, 0.87)
      const [a, b] = point(Math.floor(t * count), random(0.1, 0.96))
      const len = random(0.025, 0.135) * h
      ctx.globalAlpha = (1 - t ** 3) * (side > 0 ? 0.74 : 0.44)
      path(
        [
          [a, b],
          [a + len * side * 0.55, b + len * 0.28],
          [a + len * side, b + len],
        ],
        null,
        random(0, 1) < 0.13 ? '#fff6c2' : ink,
        weight * random(0.4, 1.1),
      )
    }
    ctx.globalAlpha = 1
    path(face.slice(0, 55), null, '#39261dc9', weight * 1.4)
  }
  path(spine.slice(0, 48), null, '#39261dc9', weight * 1.3)
}

for (let v = 0; v < 8; v++) {
  // Bare rock at three sizes, then snow caps at five.
  for (const [row, base] of peakHeights.entries()) {
    peak(192 * v + 96, 96 * row + 92, base * random(0.88, 1.08), row >= 3 ? random(0.26, 0.47) : 0)
  }
  fir(16 * v + 8, trees + 20, random(9, 13), v)
  fir(16 * v + 8, trees + 44, random(14, 19), v)
}
const sheet = createCanvas(width, height)
const dest = sheet.getContext('2d')
dest.imageSmoothingQuality = 'high'
dest.drawImage(canvas, 0, 0, width, height)
writeFileSync(join(__dirname, '../../assets/textures/map/ink.png'), sheet.toBuffer('image/png'))
