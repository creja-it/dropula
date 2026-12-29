import { Composition } from "remotion";
import { Demo, DEMO, Release, RELEASE } from "./Video";

const FPS = 60;
const sizes = { Wide: [1920, 1080], Tall: [1080, 1350] } as const;

/** Demo loops, for the README. Release adds the sizes and the name, for the posts. */
export const Root = () =>
  Object.entries(sizes).flatMap(([name, [width, height]]) => [
    <Composition key={`Demo${name}`} id={`Demo${name}`} component={Demo} fps={FPS} width={width} height={height} durationInFrames={Math.round(DEMO * FPS)} />,
    <Composition key={`Release${name}`} id={`Release${name}`} component={Release} fps={FPS} width={width} height={height} durationInFrames={Math.round(RELEASE * FPS)} />,
  ]);
