// From the project root run node tools/cinematic/bake_crown.cjs.
// Only Node and Godot are needed. The survey has no canvas in this mode.
const fs = require('node:fs')
const { execFileSync } = require('node:child_process')
const { shore, routes, pier, polyline, relief, canopy, n } = require('./arena_plan.cjs')(null)
const { min, max, abs, round, ceil, floor, hypot, exp, sqrt } = Math

const step = 2, halfX = 1024, halfZ = 896
const width = 2 * halfX / step + 1, height = 2 * halfZ / step + 1
const count = width * height
const heights = Buffer.alloc(count * 2)
const cover = Buffer.alloc(count * 3)

function clamp(t) {
  return min(1, max(0, t))
}
function blend(a, b, t) {
  return a + (b - a) * t
}
function smooth(a, b, value) {
  const t = clamp((value - a) / (b - a))
  return t * t * (3 - 2 * t)
}

// Project grid points onto nearby segments of a surveyed line.
function trace([x, z], [u, v], reach, visit) {
  const left = max(0, ceil((min(x, u) + halfX - reach) / step))
  const right = min(width - 1, floor((max(x, u) + halfX + reach) / step))
  const top = max(0, ceil((min(z, v) + halfZ - reach) / step))
  const bottom = min(height - 1, floor((max(z, v) + halfZ + reach) / step))
  const dx = u - x, dz = v - z, len2 = dx * dx + dz * dz
  for (let row = top; row <= bottom; row++)
    for (let col = left; col <= right; col++) {
      const a = col * step - halfX - x, b = row * step - halfZ - z
      const t = clamp((a * dx + b * dz) / len2)
      const d2 = (a - t * dx) ** 2 + (b - t * dz) ** 2
      if (d2 < reach * reach) visit(row * width + col, d2, t)
    }
}

// A signed distance to the original shore preserves gullies and narrow inlets.
const coast = new Float32Array(count).fill(145 * 145)
const rows = Array.from({ length: height }, () => [])
for (let i = 0; i < shore.length; i++) {
  const a = shore[i], b = shore[(i + 1) % shore.length]
  trace(a, b, 145, (j, d2) => { coast[j] = min(coast[j], d2) })
  const top = ceil((min(a[1], b[1]) + halfZ) / step)
  for (let j = top; j * step - halfZ < max(a[1], b[1]); j++) {
    const t = (j * step - halfZ - a[1]) / (b[1] - a[1])
    rows[j].push(blend(a[0], b[0], t))
  }
}
rows.forEach((crossings, j) => {
  crossings.sort((a, b) => a - b)
  let k = 0
  for (let col = 0; col < width; col++) {
    while (col * step - halfX >= crossings[k]) k++
    const i = j * width + col
    coast[i] = sqrt(coast[i]) * (k % 2 ? 1 : -1)
  }
})

// Round the ridges where two inlets are equally close. Smooth along both
// axes, but keep the actual surveyed waterline and the landing fixed.
const dunes = coast.slice()
const scratch = new Float32Array(count)
for (let pass = 0; pass < 3; pass++) {
  for (const stride of [1, width]) {
    scratch.set(dunes)
    for (let i = 6 * stride; i < count - 6 * stride; i++) {
      if (coast[i] <= -20 || coast[i] >= 145) continue
      let sum = scratch[i]
      for (let j = 1; j <= 6; j++) sum += scratch[i - stride * j] + scratch[i + stride * j]
      dunes[i] = sum / 13
    }
  }
}

// Isolated broadleaf stands in East Meadow. The first seven follow the
// survey's groups of trees. Keep a clear verge along every road.
const copses = [
  [492, 152], [370, 413], [261, 405], [689, -158], [675, 259], [808, 121], [529, -232],
  [509, -80], [510, 80], [642, 118], [716, 22], [483, 307], [371, 340], [211, 442], [544, 386],
]

// Heights at the control points in arena_plan.cjs. The two routes to North
// Bluff gain elevation well before the high cliffs, keeping the grade walkable.
const profiles = [
  [20, 17, 10, 5, 0],
  [20, 23, 27, 45, 95, 150, 197.47, 175, 127, 94, 41, 20],
  [23, 34, 46, 51, 39, 26, 19, 15, 13, 12, 10],
  [19, 16, 18, 20],
  [20, 16, 12, 11, 12, 15, 12, 10, 11, 12, 15, 17, 20],
  [12, 15, 14, 9, 8, 8, 5],
  [11, 24, 50, 54, 38, 24, 20],
  [197.47, 145, 74, 68, 78, 34, 24],
]
const edge = new Float32Array(count).fill(100)
const grade = new Float32Array(count)
const weight = new Float32Array(count)
routes.forEach((route, r) => {
  const profile = polyline(profiles[r].map((h) => [h, 0]))
  if (profile.length !== route.length) throw Error('Survey profile mismatch for route ' + r)
  const radius = 8.5 * (r === 0 ? 1.35 : r === 1 || r === 4 ? 0.77 : 0.48)
  for (let j = 1; j < route.length; j++) {
    const a = route[j - 1], b = route[j]
    const length = hypot(a[0] - b[0], a[1] - b[1])
    trace(a, b, 48, (i, d2, t) => {
      // Blend the grades across forks and switchbacks, avoiding steps where
      // the identity of the closest segment changes.
      const w = length * exp(-d2 / 165)
      grade[i] += w * blend(profile[j - 1][0], profile[j][0], t)
      weight[i] += w
      edge[i] = min(edge[i], sqrt(d2) - radius)
    })
  }
})

function sample(i, x, z) {
  const landing = smooth(33, 12, abs(x)) * smooth(584, 604, z)
  const d = blend(coast[i], dunes[i], smooth(1, 16, coast[i]) * (1 - landing))
  if (d <= -96) return -24
  const sand = smooth(128, 350, z) * smooth(-565, -335, x)
  const wave = n(x, z, 61) * 13 + n(x, z, 15) * 6 + n(x, z, 6) * 4
  const beach = smooth(18 + 59 * sand + wave, 2 + 59 * sand + wave, d) * smooth(-26, -5, d)
  cover[3 * i + 1] = round(255 * beach)
  if (d < 0) {
    const shelf = max(-24, d * blend(0.38, 0.077, sand))
    return blend(shelf, -24, smooth(-18, -96, d))
  }

  const apron = hypot(x / 431, z / 367)
  if (apron < 0.99) return 20
  const road = edge[i] + 0.29 * wave + n(x, z, 5)
  const path = smooth(2.5, -2, road) * smooth(627, 608, z)
  cover[3 * i + 2] = round(255 * path)

  const rough = n(x, z, 9) + 0.45 * n(x, z, 4)
  // Extend the bluff along two spurs. This lets the ascent follow the
  // contours instead of raising a narrow embankment across the gullies.
  const spur = (a, b, w, h) => exp(-(((x - a) / w) ** 2 + ((z - b) / h) ** 2))
  const hill = relief(x, z) + 48 * spur(-505, -286, 112, 96) + 23 * spur(-235, -371, 116, 82)
    + 15 * spur(-160, -528, 135, 105)
  const rock = smooth(34, 105, hill) + (1 - sand) * smooth(55, 10, d)
  const base = 10 + 0.48 * hill + 0.32 * wave
  let h = blend(base, hill, smooth(18, 42, hill))
  h += rough * (0.9 + 5 * rock) + rock * (5 * abs(n(x, z, 18)) - 1)
  const foreshore = d * blend(0.44, 0.077, sand)
  h = blend(foreshore, max(3, h), smooth(0, 96 + sand * 45, d))
  h = blend(20, h, smooth(1.01, 1.21, apron))
  // Cut a bench for each trail with a softer, rough shoulder beyond the verge.
  if (weight[i]) {
    const bed = grade[i] / weight[i] + rough * 0.13
    h = blend(h, bed, smooth(32 + wave, 0, edge[i]) * smooth(1.01, 1.12, apron))
  }
  // Clear a level viewpoint and break away the lip toward the bowl.
  const bluff = hypot(x + 415, z + 491)
  const downhill = (x + 415) * 0.646 + (z + 491) * 0.763
  h = blend(h, 197.47, smooth(24, 7, bluff))
  h = min(h, 197.47 - 0.48 * max(0, downhill - 2.2) + 0.0009 * bluff ** 2)
  // Recess the sand just below the first boards and grade back to sea level.
  h = blend(h, min(2, 2 - 0.03 * (z - 606.8), 2 * d / (pier[1] - 614)), landing)

  let forest = smooth(0.26, 0.94, canopy(x, z))
  if (x > 180 && edge[i] > 6) {
    for (const [u, v] of copses) {
      if (abs(x - u) > 28 || abs(z - v) > 28) continue
      const radius = hypot(x - u, z - v) + 4 * rough + 0.35 * wave
      forest = max(forest, 0.75 * smooth(20, 7, radius))
    }
  }
  const grove = smooth(1.03, 1.18, apron) * smooth(17, 45, d) * smooth(154, 93, h)
  cover[3 * i] = round(255 * forest * grove * (1 - beach) * (1 - path))
  return h
}

for (let i = 0; i < count; i++) {
  const x = (i % width) * step - halfX, z = floor(i / width) * step - halfZ
  heights.writeInt16LE(round(100 * sample(i, x, z)), i * 2)
}

// Both mesh triangles must stay below the player's 50 degree floor limit.
const cm = (i) => heights.readInt16LE(i * 2)
const maxRise = 100 * step * Math.tan(50 * Math.PI / 180)
for (let i = 0; i < count; i++) {
  if (cover[3 * i + 2] < 128) continue
  const a = cm(i), b = cm(i + 1), c = cm(i + width), d = cm(i + width + 1)
  if (max(hypot(a - b, a - c), hypot(d - b, d - c)) > maxRise)
    throw Error('Unwalkable trail at grid cell ' + i)
}

fs.mkdirSync('.godot', { recursive: true })
fs.mkdirSync('data/crown', { recursive: true })
fs.writeFileSync('.godot/crown_height.bin', heights)
fs.writeFileSync('.godot/crown_cover.bin', cover)
const save = 'res://tools/cinematic/save_crown.gd'
execFileSync('godot', ['--headless', '--path', '.', '-s', save, '--', width, height], { stdio: 'inherit' })
