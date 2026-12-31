extends RefCounted
## Preserve historical grid sizes when opening archives.
const WIDTHS := [512,1024,2048]
const LOADABLE := [128,256,512,1024,2048]
const LABELS := ["紧凑","小型","标准"]
const BASE := {128:32,256:80,512:256,1024:768,2048:1536}
const MAX_START := {128:384,256:768,512:1536,1024:4096,2048:4096}
const BUDGET := {128:640,256:1600,512:4800,1024:12000,2048:12000}
