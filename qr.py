CAPACITY = [26, 44, 70, 100, 134, 172, 196, 242, 292, 346]
CHECK = [7, 10, 15, 20, 26, 18, 20, 24, 30, 18]
BLOCKS = [1, 1, 1, 1, 1, 2, 2, 2, 2, 4]
MASKS = [
    lambda x, y: (x + y) % 2, lambda x, y: y % 2, lambda x, y: x % 3, lambda x, y: (x + y) % 3,
    lambda x, y: (x // 3 + y // 2) % 2, lambda x, y: x * y % 2 + x * y % 3, lambda x, y: (x * y % 2 + x * y % 3) % 2, lambda x, y: ((x + y) % 2 + x * y % 3) % 2,
]


def times(a, b):
    result = 0
    for bit in range(7, -1, -1):
        result = (result << 1) ^ ((result >> 7) * 0x11D)
        result ^= (b >> bit & 1) * a
    return result


def checksum(data, size):
    divisor = [0] * (size - 1) + [1]
    root = 1
    for _ in range(size):
        for at in range(size):
            divisor[at] = times(divisor[at], root)
            if at + 1 < size:
                divisor[at] ^= divisor[at + 1]
        root = times(root, 2)
    rest = [0] * size
    for byte in data:
        factor = byte ^ rest.pop(0)
        rest.append(0)
        rest = [value ^ times(part, factor) for value, part in zip(rest, divisor)]
    return rest


def codewords(data, version):
    blocks = BLOCKS[version - 1]
    size = CHECK[version - 1]
    total = CAPACITY[version - 1]
    room = total - size * blocks
    bits = "0100" + format(len(data), "08b" if version < 10 else "016b") + "".join(format(byte, "08b") for byte in data)
    bits += "0" * min(4, room * 8 - len(bits))
    bits += "0" * (-len(bits) % 8)
    raw = [int(bits[at:at + 8], 2) for at in range(0, len(bits), 8)]
    raw += [(0xEC, 0x11)[at % 2] for at in range(room - len(raw))]
    short = blocks - total % blocks
    length = total // blocks - size
    parts = []
    at = 0
    for index in range(blocks):
        end = at + length + (index >= short)
        parts.append(raw[at:end])
        at = end
    checks = [checksum(part, size) for part in parts]
    mixed = [part[at] for at in range(length + 1) for part in parts if at < len(part)]
    return mixed + [check[at] for at in range(size) for check in checks]


def draw(words, version, mask):
    side = version * 4 + 17
    grid = [[None] * side for _ in range(side)]

    def put(x, y, dark):
        if 0 <= x < side and 0 <= y < side:
            grid[y][x] = bool(dark)

    for at in range(side):
        put(6, at, at % 2 == 0)
        put(at, 6, at % 2 == 0)
    for left, top in ((3, 3), (side - 4, 3), (3, side - 4)):
        for y in range(-4, 5):
            for x in range(-4, 5):
                put(left + x, top + y, max(abs(x), abs(y)) not in (2, 4))
    if version > 1:
        count = version // 7 + 2
        step = (version * 4 + count * 2 + 1) // (count * 2 - 2) * 2
        spots = [6] + [side - 7 - at * step for at in range(count - 1)][::-1]
        for cy in spots:
            for cx in spots:
                if (cx, cy) in ((6, 6), (6, side - 7), (side - 7, 6)):
                    continue
                for y in range(-2, 3):
                    for x in range(-2, 3):
                        put(cx + x, cy + y, max(abs(x), abs(y)) != 1)
    if version >= 7:
        rest = version
        for _ in range(12):
            rest = rest << 1 ^ (rest >> 11) * 0x1F25
        bits = version << 12 | rest
        for at in range(18):
            put(side - 11 + at % 3, at // 3, bits >> at & 1)
            put(at // 3, side - 11 + at % 3, bits >> at & 1)
    rest = 1 << 3 | mask
    for _ in range(10):
        rest = rest << 1 ^ (rest >> 9) * 0x537
    bits = ((1 << 3 | mask) << 10 | rest) ^ 0x5412
    bit = lambda at: bits >> at & 1
    for at in range(6):
        put(8, at, bit(at))
    put(8, 7, bit(6))
    put(8, 8, bit(7))
    put(7, 8, bit(8))
    for at in range(9, 15):
        put(14 - at, 8, bit(at))
    for at in range(8):
        put(side - 1 - at, 8, bit(at))
    for at in range(8, 15):
        put(8, side - 15 + at, bit(at))
    put(8, side - 8, True)
    at = 0
    for right in range(side - 1, 0, -2):
        if right <= 6:
            right -= 1
        for step in range(side):
            for x in (right, right - 1):
                y = side - 1 - step if (right + 1) & 2 == 0 else step
                if grid[y][x] is None:
                    dark = at < len(words) * 8 and words[at >> 3] >> (7 - (at & 7)) & 1
                    grid[y][x] = bool(dark) ^ (MASKS[mask](x, y) == 0)
                    at += 1
    return grid


def penalty(grid):
    side = len(grid)
    total = 0
    for lines in (grid, list(zip(*grid))):
        for line in lines:
            text = "".join("1" if dark else "0" for dark in line)
            for run in text.replace("01", "0 1").replace("10", "1 0").split():
                total += len(run) - 2 if len(run) >= 5 else 0
            total += 40 * (text.count("10111010000") + text.count("00001011101"))
    total += 3 * sum(grid[y][x] == grid[y][x + 1] == grid[y + 1][x] == grid[y + 1][x + 1] for y in range(side - 1) for x in range(side - 1))
    return total + abs(sum(map(sum, grid)) * 20 - side * side * 10) // (side * side) * 10


def encode(data):
    for version in range(1, 11):
        room = CAPACITY[version - 1] - CHECK[version - 1] * BLOCKS[version - 1]
        if len(data) + (2 if version < 10 else 3) <= room:
            words = codewords(data, version)
            best = min((draw(words, version, mask) for mask in range(8)), key=penalty)
            return ["".join("1" if dark else "0" for dark in row) for row in best]
    return []
