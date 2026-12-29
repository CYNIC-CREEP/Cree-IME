function linearChannel(hex:string) {
  const value = Number.parseInt(hex, 16) / 255
  return value <= 0.04045 ? value / 12.92 : ((value + 0.055) / 1.055) ** 2.4
}

// The native picker and saved themes both supply opaque #RRGGBB swatches.
// Choose whichever of black and white has the higher contrast ratio.
export function useDarkInk(color:string):boolean {
  const luminance = 0.2126 * linearChannel(color.slice(1, 3))
                  + 0.7152 * linearChannel(color.slice(3, 5))
                  + 0.0722 * linearChannel(color.slice(5, 7))
  return (luminance + 0.05) / 0.05 >= 1.05 / (luminance + 0.05)
}
