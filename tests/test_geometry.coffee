assert = require 'assert'
{ Point, Vector2D, BoundingBox, LineSegment, Arc } = require '../src/core/geometry'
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

describe 'Point Primitives & Operations', ->
  it 'instantiates with rounded integer nanometers', ->
    p = new Point(10.4, 20.6)
    assert.strictEqual p.x, 10
    assert.strictEqual p.y, 21

  it 'performs vector addition, subtraction and scaling', ->
    p1 = new Point(100, 200)
    p2 = new Point(50, 75)
    sum = p1.add(p2)
    assert.strictEqual sum.x, 150
    assert.strictEqual sum.y, 275

    diff = p1.sub(p2)
    assert.strictEqual diff.x, 50
    assert.strictEqual diff.y, 125

    scaled = p1.scale(2.5)
    assert.strictEqual scaled.x, 250
    assert.strictEqual scaled.y, 500

  it 'calculates Euclidean and Manhattan distances', ->
    p1 = new Point(0, 0)
    p2 = new Point(300, 400)
    assert.strictEqual p1.distSq(p2), 250000
    assert.strictEqual p1.dist(p2), 500
    assert.strictEqual p1.manhattanDist(p2), 700

  it 'rotates points around origin and arbitrary pivots', ->
    p = new Point(100, 0)
    rot90 = p.rotateDeg(90)
    assert.strictEqual rot90.x, 0
    assert.strictEqual rot90.y, 100

    pivot = new Point(50, 50)
    pPivot = new Point(150, 50)
    rotAround = pPivot.rotateDeg(90, pivot)
    assert.strictEqual rotAround.x, 50
    assert.strictEqual rotAround.y, 150

describe 'Vector2D Operations', ->
  it 'normalizes and computes lengths and perpendicular normals', ->
    v = new Vector2D(30, 40)
    assert.strictEqual v.length(), 50
    norm = v.normalize()
    assert.strictEqual Math.round(norm.dx * 100), 60
    assert.strictEqual Math.round(norm.dy * 100), 80

    perp = v.perpendicular()
    assert.strictEqual perp.dx, -40
    assert.strictEqual perp.dy, 30
    assert.strictEqual v.dot(perp), 0

describe 'LineSegment & Geometric Distance', ->
  it 'computes line segment lengths and angles', ->
    seg = new LineSegment(new Point(0, 0), new Point(100, 0))
    assert.strictEqual seg.length(), 100
    assert.strictEqual seg.angle(), 0

  it 'projects points onto segment to find closest point and distance', ->
    seg = new LineSegment(new Point(0, 0), new Point(100, 0))
    # Query point directly above segment
    ptAbove = new Point(50, 30)
    closest = seg.closestPointTo(ptAbove)
    assert.strictEqual closest.x, 50
    assert.strictEqual closest.y, 0
    assert.strictEqual seg.distanceToPoint(ptAbove), 30

    # Query point beyond p2
    ptBeyond = new Point(150, 40)
    closestBeyond = seg.closestPointTo(ptBeyond)
    assert.strictEqual closestBeyond.x, 100
    assert.strictEqual closestBeyond.y, 0

  it 'measures continuous distance without rounding the projected point', ->
    base = new LineSegment(new Point(0, 0), new Point(1, 1))
    reverse = new LineSegment(base.p2, base.p1)
    for seg in [base, reverse]
      for pt in [new Point(1, 0), new Point(0, 1)]
        assert.ok Math.abs(seg.distanceToPoint(pt) - Math.SQRT1_2) < 1e-14
      assert.strictEqual seg.distanceToPoint(new Point(-1, 0)), 1
      assert.strictEqual seg.distanceToPoint(new Point(2, 1)), 1
      assert.strictEqual seg.distanceToPoint(new Point(1, 1)), 0
    assert.deepStrictEqual base.closestPointTo(new Point(1, 0)), new Point(1, 1)
    pointSeg = new LineSegment(new Point(2, 3), new Point(2, 3))
    assert.strictEqual pointSeg.distanceToPoint(new Point(5, 7)), 5

  it 'detects line segment intersections and calculates crossing points', ->
    s1 = new LineSegment(new Point(0, 50), new Point(100, 50))
    s2 = new LineSegment(new Point(50, 0), new Point(50, 100))
    assert.strictEqual s1.intersects(s2), true
    pt = s1.intersectionPoint(s2)
    assert.ok pt?
    assert.strictEqual pt.x, 50
    assert.strictEqual pt.y, 50

    s3 = new LineSegment(new Point(0, 0), new Point(10, 0))
    s4 = new LineSegment(new Point(0, 10), new Point(10, 10))
    assert.strictEqual s3.intersects(s4), false

describe 'BoundingBox Operations', ->
  it 'encloses points and expands correctly', ->
    bb = new BoundingBox()
    bb.expandToPoint(new Point(10, 20))
    bb.expandToPoint(new Point(100, 200))
    assert.strictEqual bb.width(), 90
    assert.strictEqual bb.height(), 180
    assert.strictEqual bb.containsPoint(new Point(50, 50)), true
    assert.strictEqual bb.containsPoint(new Point(5, 5)), false

  it 'computes unions and intersections between boxes', ->
    b1 = new BoundingBox(0, 0, 50, 50)
    b2 = new BoundingBox(30, 30, 80, 80)
    assert.strictEqual b1.intersects(b2), true
    inter = b1.intersection(b2)
    assert.strictEqual inter.minX, 30
    assert.strictEqual inter.minY, 30
    assert.strictEqual inter.maxX, 50
    assert.strictEqual inter.maxY, 50

console.log 'All Geometry tests passed.'

describe 'Empty bounding box intersections', ->
  it 'does not report a shrunken past zero box as overlapping', ->
    outer = new BoundingBox(0, 0, 4, 4)
    empty = outer.expandByMargin(-3)
    assert.strictEqual empty.isValid(), false
    assert.strictEqual outer.intersects(empty), false
    assert.strictEqual empty.intersects(outer), false
    assert.strictEqual outer.intersection(empty).isValid(), false

  it 'still considers corner-touching nonempty boxes intersecting', ->
    left = new BoundingBox(0, 0, 4, 4)
    right = new BoundingBox(4, 4, 8, 8)
    assert.strictEqual left.intersects(right), true
    corner = left.intersection(right)
    assert.strictEqual corner.isValid(), true
    assert.deepStrictEqual corner.center(), new Point(4, 4)

describe 'Closed segment intersection boundaries', ->
  it 'recognizes endpoint contacts, overlap, and point segments symmetrically', ->
    segment = (x1, y1, x2, y2) -> new LineSegment(new Point(x1, y1), new Point(x2, y2))
    base = segment(0, 0, 10, 0)
    for [other, expected] in [
      [segment(10, 0, 10, 5), true]
      [segment(5, 0, 15, 0), true]
      [segment(10, 0, 20, 0), true]
      [segment(5, 0, 5, 0), true]
      [segment(5, 1, 5, 1), false]
      [segment(11, 0, 20, 0), false]
      [segment(0, 1, 10, 1), false]
    ]
      assert.strictEqual base.intersects(other), expected
      assert.strictEqual other.intersects(base), expected
      reversed = new LineSegment(base.p2, base.p1)
      assert.strictEqual reversed.intersects(other), expected
    assert.strictEqual base.intersectionPoint(segment(5, 0, 15, 0)), null
    assert.deepStrictEqual base.intersectionPoint(segment(10, 0, 10, 5)), new Point(10, 0)

describe 'Exact integer segment predicates', ->
  it 'distinguishes small determinants at large but exactly represented coordinates', ->
    for n in [2 ** 27, 2 ** 30, 2 ** 40]
      for shift in [0, -(2 ** 42), 2 ** 42]
        point = (x, y) -> new Point(x + shift, y + shift)
        base = new LineSegment(point(0, 0), point(n, n - 1))
        near = point(n - 1, n - 2)
        offLine = new LineSegment(near, near)
        assert.strictEqual base.intersects(offLine), false
        assert.strictEqual offLine.intersects(base), false
        crossing = new LineSegment(point(1, 1), near)
        assert.strictEqual base.intersects(crossing), true
        assert.deepStrictEqual base.intersectionPoint(crossing), point(n / 2, n / 2)
        assert.deepStrictEqual crossing.intersectionPoint(base), point(n / 2, n / 2)

  it 'matches an independent exact parametric intersection oracle', ->
    cross = (x, y, u, v) -> x * v - y * u
    exact = (a, b) ->
      ax = BigInt(a.p1.x)
      ay = BigInt(a.p1.y)
      bx = BigInt(b.p1.x)
      bY = BigInt(b.p1.y)
      rx = BigInt(a.p2.x) - ax
      ry = BigInt(a.p2.y) - ay
      sx = BigInt(b.p2.x) - bx
      sy = BigInt(b.p2.y) - bY
      det = cross(rx, ry, sx, sy)
      if det isnt BigInt(0)
        t = cross(bx - ax, bY - ay, sx, sy)
        u = cross(bx - ax, bY - ay, rx, ry)
        if det < BigInt(0)
          det = -det
          t = -t
          u = -u
        return BigInt(0) <= t <= det and BigInt(0) <= u <= det
      return false unless cross(bx - ax, bY - ay, rx, ry) is BigInt(0)
      return false unless cross(bx - ax, bY - ay, sx, sy) is BigInt(0)
      a.boundingBox().intersects(b.boundingBox())

    count = 0
    n = 2 ** 30
    for shift in [0, -(2 ** 42), 2 ** 42]
      points = [[0, 0], [1, 1], [n, n - 1], [n - 1, n - 2], [0, n], [n, 0], [n - 2, n - 3]]
      points = (new Point(x + shift, y + shift) for [x, y] in points)
      segments = []
      for a in points
        for b in points
          segments.push new LineSegment(a, b)
      for first in segments
        for second in segments
          assert.strictEqual first.intersects(second), exact(first, second)
          count++
    assert.strictEqual count, 7203
    console.log "    Verified #{count} independent exact parametric segment comparisons"
