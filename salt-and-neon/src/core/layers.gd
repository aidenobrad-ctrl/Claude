class_name Layers
## Physics layer bits (see Project Settings > Layer Names > 3D Physics).
## Static so tools, tests and @tool scripts can use them without autoloads.

const WORLD := 1 << 0
const CHARACTERS := 1 << 1
const VEHICLES := 1 << 2
const PROPS := 1 << 3
const WATER := 1 << 4
## Everything characters and the camera treat as solid scenery.
const ENVIRONMENT := WORLD | VEHICLES | PROPS
