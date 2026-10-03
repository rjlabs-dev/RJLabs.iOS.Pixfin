// The staged data the command line writes before every bundle. `@stage` is a webpack alias
// to the stage folder in use (see cli/webpack.ts); src/stage.ts gives it its type.
declare module "@stage/stage.json" {
  const data: unknown;
  export default data;
}

// Images imported from the source tree are bundled and imported as their URL.
declare module "*.png" {
  const url: string;
  export default url;
}
