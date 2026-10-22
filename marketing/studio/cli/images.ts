// Images scaled as they're staged: a capture drawn far smaller than its own pixels is scaled to
// about that size first, since Chrome samples an image under a 3D transform without mipmaps.

import { execFileSync } from "node:child_process";
import { StudioError } from "./repo.ts";

/** An image scaled to `size` with Lanczos, as a PNG: a capture staged at about the size it is drawn at. */
export function scaleImage(options: { readonly image: string; readonly out: string; readonly size: readonly [number, number] }) {
  const { image, out, size } = options;
  try {
    execFileSync(
      "ffmpeg",
      ["-y", "-v", "error", "-i", image, "-vf", `scale=${size[0]}:${size[1]}:flags=accurate_rnd+full_chroma_int+lanczos`, "-frames:v", "1", out],
      { stdio: ["ignore", "ignore", "pipe"] },
    );
  } catch (error) {
    throw new StudioError(`ffmpeg couldn't scale ${image}: ${String((error as { stderr?: unknown }).stderr ?? error).trim()}`);
  }
}
