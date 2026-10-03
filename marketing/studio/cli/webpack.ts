import type { WebpackConfiguration, WebpackOverrideFn } from "@remotion/bundler";

/**
 * Points the bundle's `@stage` import at one stage folder. Remotion Studio and every render
 * stage into their own folder, and this is what tells the bundle which one it reads:
 * remotion.config.ts applies it for Studio, the render command for its bundle.
 */
export const stageAlias =
  (stageDir: string): WebpackOverrideFn =>
  (config: WebpackConfiguration) => ({
    ...config,
    resolve: {
      ...config.resolve,
      alias: { ...(config.resolve?.alias as Record<string, string> | undefined), "@stage": stageDir },
    },
  });
