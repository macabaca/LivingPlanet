extends RefCounted
## Preserve historical grid sizes when opening archives.
const WIDTHS := [512,1024,2048,4096]
const LOADABLE := [128,256,512,1024,2048,4096]
const LABELS := ["紧凑","小型","标准","大型"]
const BASE := {128:32,256:80,512:256,1024:768,2048:1536,4096:3072}
const MAX_START := {128:384,256:768,512:1536,1024:4096,2048:4096,4096:8192}
const BUDGET := {128:640,256:1600,512:4800,1024:16000,2048:24000,4096:40000}
