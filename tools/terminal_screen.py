"""Small streaming VT screen oracle for native terminal fixture tests.

Handles the cursor, SGR and erase operations emitted by tui_term. This is test
scaffolding, not a terminal implementation shipped by any application.
"""
import re
import unicodedata

CSI = re.compile(rb'\x1b\[([0-?]*)([ -/]*)([@-~])')


class Screen:
    def __init__(self, rows, cols):
        self.pending = b''
        self.row = self.col = 0
        self.inv = False
        self.resize(rows, cols)

    def resize(self, rows, cols):
        self.rows, self.cols = rows, cols
        self.glyph = [[' '] * cols for _ in range(rows)]
        self.inverse = [[False] * cols for _ in range(rows)]
        self.tail = [[False] * cols for _ in range(rows)]
        self.row = self.col = 0

    def text(self):
        return '\n'.join(''.join(row) for row in self.glyph)

    def feed(self, data):
        data = self.pending + data
        i = 0
        while i < len(data):
            byte = data[i]
            if byte == 0x1b:
                if i + 1 >= len(data): break
                if data[i + 1] == ord('['):
                    m = CSI.match(data, i)
                    if not m: break
                    self.control(m.group(1).decode(), m.group(3).decode())
                    i = m.end()
                    continue
                i += 2
                continue
            if byte == 13:
                self.col = 0
                i += 1
                continue
            if byte == 10:
                self.row = min(self.row + 1, self.rows - 1)
                i += 1
                continue
            size = 1 if byte < 0x80 else 2 if 0xc2 <= byte <= 0xdf else 3 if 0xe0 <= byte <= 0xef else 4 if 0xf0 <= byte <= 0xf4 else 1
            if i + size > len(data): break
            glyph = data[i:i + size].decode(errors='replace')
            size = max(1, size)
            i += size
            if ord(glyph[0]) < 32: continue
            width = 0 if unicodedata.combining(glyph[0]) or unicodedata.category(glyph[0]) == 'Cf' else 2 if unicodedata.east_asian_width(glyph[0]) in ('W', 'F') else 1
            if width == 0: continue
            if self.row < self.rows and self.col < self.cols:
                # Writing on either half of an existing wide glyph erases it.
                if self.tail[self.row][self.col] and self.col > 0:
                    self.glyph[self.row][self.col - 1] = ' '
                if self.col + 1 < self.cols and self.tail[self.row][self.col + 1]:
                    self.glyph[self.row][self.col + 1] = ' '
                    self.tail[self.row][self.col + 1] = False
                self.glyph[self.row][self.col] = glyph
                self.inverse[self.row][self.col] = self.inv
                self.tail[self.row][self.col] = False
                if width == 2 and self.col + 1 < self.cols:
                    self.glyph[self.row][self.col + 1] = ' '
                    self.tail[self.row][self.col + 1] = True
                    self.inverse[self.row][self.col + 1] = self.inv
            self.col = min(self.col + width, self.cols)
        self.pending = data[i:]

    def control(self, params, final):
        if '?' in params:
            if params == '?1049' and final == 'h': self.resize(self.rows, self.cols)
            return
        values = [int(p) if p else 0 for p in params.split(';')] if params else [0]
        if final in 'Hf':
            self.row = max(0, min((values[0] or 1) - 1, self.rows - 1))
            self.col = max(0, min(((values[1] if len(values) > 1 else 1) or 1) - 1, self.cols - 1))
        elif final == 'm':
            i = 0
            while i < len(values):
                value = values[i]
                if value in (38, 48) and i + 1 < len(values):
                    i += 5 if values[i + 1] == 2 else 3
                    continue
                if value in (0, 27): self.inv = False
                elif value == 7: self.inv = True
                i += 1
        elif final == 'J' and values[0] == 2:
            self.resize(self.rows, self.cols)
        elif final == 'K':
            start, stop = (self.col, self.cols) if values[0] == 0 else (0, self.col + 1) if values[0] == 1 else (0, self.cols)
            for col in range(start, stop):
                self.glyph[self.row][col] = ' '
                self.tail[self.row][col] = False
                self.inverse[self.row][col] = self.inv
