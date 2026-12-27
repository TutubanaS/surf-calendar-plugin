// How the model's grids lie in art/model.bin.gz: every number as what it differs from its neighbours (left and above, less the
// one between them), the high bytes of all of them first and the low ones after. The same numbers to the last digit in half the
// bytes; art/bay.js puts them back together.
export function tidy(a, w) {
  const n = a.length, wide = a.BYTES_PER_ELEMENT === 2, out = Buffer.alloc(n * a.BYTES_PER_ELEMENT);
  for (let i = 0; i < n; i++) {
    const x = i % w, v = a[i] - (x ? a[i - 1] : 0) - (i >= w ? a[i - w] : 0) + (x && i >= w ? a[i - w - 1] : 0);
    if (wide) { out[i] = v >> 8 & 255; out[n + i] = v & 255; } else out[i] = v & 255;
  }
  return out;
}
