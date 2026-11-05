// The product page header: the goldfish companion and dedicated localized creative copy.
// Read by Node and bundled by webpack, so this file imports nothing at runtime.

export const HEADER_ASSET = "Header";
export const HEADER_FILE = "header.png";
export const HEADER_SIZE = [3840, 1646] as const;

/**
 * Everything important stays inside this box. Measured from App Store Connect's previews:
 * iPhone crops to the middle ~2500 px, with controls down to y 684 at the outer corners;
 * landscape iPad crops to y 159–1309, with controls down to ~380. This box clears both;
 * it is wider than Apple's template area to keep the headline readable on a phone.
 */
export const HEADER_SAFE_AREA = { x: 920, y: 443, width: 2000, height: 760 } as const;
