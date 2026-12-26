###
# Etch EDA: Regression Test Suite & Bug Resolution Matrix
#
# Contains test cases that reproduce bugs encountered during development,
# verifying the fix and preventing regressions across future refactorings.
###

assert = require 'assert'
Polygon = require '../src/core/polygon'
{ Point } = require '../src/core/geometry'
Board = require '../src/model/board'
Component = require '../src/model/component'
{ Pad } = require '../src/model/pad'
{ Trace } = require '../src/model/trace'
ClearanceChecker = require '../src/drc/clearance'
GeometryRulesChecker = require '../src/drc/geometry_rules'
Units = require '../src/core/units'

describe = (name, fn) ->
  console.log "  Suite: #{name}"
  fn()

it = (name, fn) ->
  try
    fn()
    console.log "    [OK] #{name}"
  catch err
    console.error "    [FAIL] #{name}: #{err.message}"
    throw err

describe 'Regression Bug Fixes', ->
  # Bug 001: cleanCollinear fixed-distance threshold caused right-angle corners
  # on small polygons to be incorrectly flagged as collinear diagonals.
  # Resolution: Replaced fixed distance metric with normalized vector cross-product
  # sin(theta) and forward dot-product direction check.
  it 'Bug 001: preserves 90-degree corners on nanometer-scale polygons during cleanCollinear', ->
    poly = new Polygon([
      new Point(0, 0)
      new Point(50, 0) # Redundant midpoint along edge (0,0)->(100,0)
      new Point(100, 0)
      new Point(100, 100)
      new Point(0, 100)
    ])
    assert.strictEqual poly.vertexCount(), 5
    poly.cleanCollinear()
    assert.strictEqual poly.vertexCount(), 4
    pts = poly.vertices
    assert.strictEqual pts[0].x, 0
    assert.strictEqual pts[0].y, 0
    assert.strictEqual pts[1].x, 100
    assert.strictEqual pts[1].y, 0
    assert.strictEqual pts[2].x, 100
    assert.strictEqual pts[2].y, 100
    assert.strictEqual pts[3].x, 0
    assert.strictEqual pts[3].y, 100

  # Bug 002: In CoffeeScript, iterating over ES6 Map.values() with `for ... in`
  # compiles to array length indexing (i < values.length) which terminates
  # immediately because MapIterator has no length property.
  # Resolution: Used CoffeeScript 2 `for ... from` to consume ES6 iterables.
  it 'Bug 002: correctly retrieves all pads across components from Map values using ES6 iterator', ->
    board = new Board({ name: 'map_iter_test' })
    c1 = new Component({ refDes: 'U1' })
    c1.addPad(new Pad({ number: '1' }))
    c1.addPad(new Pad({ number: '2' }))
    c2 = new Component({ refDes: 'U2' })
    c2.addPad(new Pad({ number: '1' }))
    board.addComponent(c1)
    board.addComponent(c2)

    pads = board.allPads()
    assert.strictEqual pads.length, 3

  # Bug 003: In ClearanceChecker, fast-rejection bounding box margin only expanded
  # by minClearance, omitting track half-widths. This caused parallel tracks with
  # encroaching edges to be skipped prematurely.
  # Resolution: Included half-widths of both tracks in bounding box expansion margin.
  it 'Bug 003: flags clearance violations when centerlines are beyond clearance but copper edges encroach', ->
    b = new Board({
      width: Units.mm(50)
      height: Units.mm(50)
      rules: { minClearanceNm: Units.mm(0.2) }
    })
    t1 = new Trace({ netId: 'NET_1', layerId: 'F.Cu' })
    t1.addSegment(new Point(Units.mm(10), Units.mm(10)), new Point(Units.mm(20), Units.mm(10)), Units.mm(0.2))

    t2 = new Trace({ netId: 'NET_2', layerId: 'F.Cu' })
    t2.addSegment(new Point(Units.mm(10), Units.mm(10.3)), new Point(Units.mm(20), Units.mm(10.3)), Units.mm(0.2))

    b.addTrace(t1)
    b.addTrace(t2)

    violations = ClearanceChecker.check(b)
    assert.strictEqual violations.length, 1

  # Bug 004: In GeometryRulesChecker, Point was referenced in mounting hole iteration
  # without being imported, leading to a ReferenceError during DRC check.
  # Resolution: Added { Point } to imports in geometry_rules.coffee.
  it 'Bug 004: checks mounting hole drill clearances without ReferenceError', ->
    b = new Board({ width: Units.mm(40), height: Units.mm(40) })
    b.addMountingHole(Units.mm(5), Units.mm(5), Units.mm(3.2))
    b.addMountingHole(Units.mm(35), Units.mm(35), Units.mm(3.2))
    violations = GeometryRulesChecker.check(b)
    # Holes are 42 mm apart (far beyond 0.5 mm clearance), should have 0 violations
    assert.strictEqual violations.length, 0

do ->
  fs = require 'fs'
  os = require 'os'
  path = require 'path'
  { spawnSync } = require 'child_process'
  scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'etch-export-'))
  root = path.resolve(__dirname, '..')
  command = [path.join(root, 'bin/etch'), 'export', path.join(root, 'examples', 'hifi_audio_dac.coffee')]
  run = (extra) -> spawnSync(process.execPath, command.concat(extra), { cwd: scratch, encoding: 'utf8' })
  try
    result = run(['--format', 'svg', '-o', 'svg'])
    assert.strictEqual result.status, 0, result.stderr
    assert.deepStrictEqual fs.readdirSync(path.join(scratch, 'svg')), ['board.svg']
    assert fs.readFileSync(path.join(scratch, 'svg', 'board.svg'), 'utf8').includes('<svg')
    result = run(['-o', 'all'])
    assert.strictEqual result.status, 0, result.stderr
    assert.deepStrictEqual fs.readdirSync(path.join(scratch, 'all')).sort(),
      ['board.svg', 'bom.csv', 'cpl.csv', 'netlist.ipc']
    for f in fs.readdirSync(path.join(scratch, 'all'))
      assert fs.statSync(path.join(scratch, 'all', f)).size > 0
    result = run(['--format', 'wrong', '-o', 'wrong'])
    assert.notStrictEqual result.status, 0
    assert not fs.existsSync(path.join(scratch, 'wrong'))
    for [options, flag, dirs] in [
      [['--format', 'svg', '--format', 'bom', '-o', 'for-format'], '--format', ['for-format']]
      [['-o', 'first-output', '--output', 'other-output'], '--output', ['first-output', 'other-output']]
    ]
      duplicate = run(options)
      assert.notStrictEqual duplicate.status, 0
      assert.ok duplicate.stderr.includes("Duplicate option: #{flag}"), duplicate.stderr
      for dir in dirs
        assert.strictEqual fs.existsSync(path.join(scratch, dir)), false

    invalid = run(['--fromat', 'svg', '-o', 'typo-out'])
    assert.strictEqual invalid.status, 2, invalid.stdout + invalid.stderr
    assert.ok invalid.stderr.includes('Unknown export option: --fromat'), invalid.stderr
    assert.strictEqual fs.existsSync(path.join(scratch, 'typo-out')), false

    result = run(['--format'])
    assert.notStrictEqual result.status, 0
    assert not fs.existsSync(path.join(scratch, 'fab_output'))
  finally
    fs.rmSync(scratch, { recursive: true, force: true })

it 'route exits unsuccessfully when a requested net cannot be routed', ->
  fs = require 'fs'
  os = require 'os'
  path = require 'path'
  { spawnSync } = require 'child_process'
  scratch = fs.mkdtempSync(path.join(os.tmpdir(), 'etch-route-'))
  root = path.resolve(__dirname, '..')
  fixture = path.join(scratch, 'board.coffee')
  execute = (endX) ->
    fs.writeFileSync fixture, """
      { defineBoard, Units } = require #{JSON.stringify(path.join(root, 'src/etch'))}
      mm = (n) -> Units.mm(n)
      module.exports = defineBoard 'routing-fixture', { width: mm(15), height: mm(12) }, (b) ->
        b.component 'R1', '0603', { x: mm(3), y: mm(6) }
        b.component 'R2', '0603', { x: mm(#{endX}), y: mm(6) }
        b.net 'LINK', ['R1.1', 'R2.1']
      """
    result = spawnSync(process.execPath, [path.join(root, 'bin/etch'), 'route', fixture],
      { cwd: scratch, encoding: 'utf8', timeout: 10000 })
    assert.ifError result.error
    result
  try
    reachable = execute(11)
    assert.strictEqual reachable.status, 0, reachable.stdout + reachable.stderr
    assert.match reachable.stdout, /Routed 1 of 1 nets/
    outside = execute(35)
    assert.match outside.stdout, /Routed 0 of 1 nets/
    assert.strictEqual outside.status, 1, outside.stdout + outside.stderr
    assert.match outside.stderr, /Unrouted nets: LINK/
  finally
    fs.rmSync(scratch, { recursive: true, force: true })

console.log 'All Bug Fix regression tests passed.'

it 'gerber rejects misspelled output options before creating output', ->
  { spawnSync } = require 'node:child_process'
  fs = require 'node:fs'
  os = require 'node:os'
  path = require 'node:path'
  scratch = fs.mkdtempSync path.join(os.tmpdir(), 'etch-gerber-')
  try
    cli = path.resolve __dirname, '../bin/etch'
    fixture = path.resolve __dirname, '../examples/keyboard_controller.coffee'
    result = spawnSync process.execPath, [cli, 'gerber', fixture, '--ouput', 'mistake'],
      cwd: scratch
      encoding: 'utf8'
    assert.equal result.status, 2, result.stdout + result.stderr
    assert.match result.stderr, /Unknown gerber option: --ouput/
    assert.deepEqual fs.readdirSync(scratch), []
    working = spawnSync process.execPath, [cli, 'gerber', fixture, '-o', 'explicit'],
      cwd: scratch
      encoding: 'utf8'
    assert.equal working.status, 0, working.stdout + working.stderr
    assert.ok fs.readdirSync(path.join(scratch, 'explicit')).length > 0
    assert.ok not fs.existsSync(path.join(scratch, 'fab_output'))
  finally
    fs.rmSync scratch, recursive: true, force: true

do ->
  fs = require 'fs'
  path = require 'path'
  { spawnSync } = require 'child_process'
  root = path.resolve(__dirname, '..')
  cli = path.join(root, 'bin/etch')
  board = path.join(root, 'examples', 'hifi_audio_dac.coffee')
  run = (args) -> spawnSync(process.execPath, [cli].concat(args), { encoding: 'utf8', timeout: 20000 })

  badOut = run(['gerber', board, '-o', '/no/such/dir/out'])
  assert.strictEqual badOut.status, 1, badOut.stdout + badOut.stderr
  assert.ok badOut.stderr.includes('Error:'), badOut.stderr
  assert.ok not badOut.stderr.includes('Fatal CLI Error'), badOut.stderr
  assert.ok not /\n\s+at /.test(badOut.stderr), badOut.stderr

  badExport = run(['export', board, '-o', '/no/such/dir/out'])
  assert.strictEqual badExport.status, 1, badExport.stdout + badExport.stderr
  assert.ok not badExport.stderr.includes('Fatal CLI Error'), badExport.stderr
  assert.ok not /\n\s+at /.test(badExport.stderr), badExport.stderr

  badPort = run(['serve', board, '--port', 'abc'])
  assert.strictEqual badPort.status, 1, badPort.stdout + badPort.stderr
  assert.ok badPort.stderr.includes('invalid port: abc'), badPort.stderr
  assert.ok not /\n\s+at /.test(badPort.stderr), badPort.stderr

  highPort = run(['serve', board, '--port', '70000'])
  assert.strictEqual highPort.status, 1, highPort.stdout + highPort.stderr
  assert.ok highPort.stderr.includes('invalid port: 70000'), highPort.stderr
  assert.ok not /\n\s+at /.test(highPort.stderr), highPort.stderr
