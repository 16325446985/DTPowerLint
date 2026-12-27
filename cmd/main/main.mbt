///|
#external
type InputResult

///|
extern "js" fn load_input(filename : String) -> InputResult =
  #| (filename) => {
  #|   const fs = require("node:fs");
  #|   let fd;
  #|   const limit = 16 * 1024 * 1024;
  #|   const fail = message => [message, new Uint8Array()];
  #|   try {
  #|     fd = fs.openSync(filename, fs.constants.O_RDONLY | (fs.constants.O_NONBLOCK || 0));
  #|     const initial = fs.fstatSync(fd);
  #|     if (!initial.isFile() || initial.size > limit) {
  #|       return fail("expected regular DTB file (max 16 MiB)");
  #|     }
  #|     const buffer = Buffer.alloc(initial.size);
  #|     let used = 0;
  #|     while (used < initial.size) {
  #|       const n = fs.readSync(fd, buffer, used, initial.size-used, used);
  #|       if (n === 0) return fail("input changed (short read)");
  #|       used += n;
  #|     }
  #|     const final = fs.fstatSync(fd);
  #|     if (final.size !== initial.size || final.mtimeMs !== initial.mtimeMs) {
  #|       return fail("input changed while reading");
  #|     }
  #|     return ["", buffer];
  #|   } catch(e) { return fail(String(e.message)); }
  #|   finally { if (fd !== undefined) { fs.closeSync(fd); } }
  #| }

///|
extern "js" fn input_error(x : InputResult) -> String =
  #| x => x[0]

///|
extern "js" fn input_bytes(x : InputResult) -> Bytes =
  #| x => x[1]

///|
extern "js" fn set_exit(code : Int32) -> Unit =
  #| code => { process.exitCode = code; }

///|
extern "js" fn print_error(message : String) -> Unit =
  #| message => console.error(message)

///|
fn read_report(filename : String) -> @dtpowerlint.DeviceReport? {
  let input = load_input(filename)
  let error = input_error(input)
  if error != "" {
    print_error("Input error: " + error)
    return None
  }
  Some(@dtpowerlint.analyze_dtb(input_bytes(input))) catch {
    @fdt.Invalid(message) => {
      print_error("DeviceTree decode error: " + message)
      None
    }
  }
}

///|
fn main {
  let args = @env.args()
  if args.length() == 3 && (args[2] == "--help" || args[2] == "-h") {
    println(
      "Usage: dtpowerlint [--json|--dot] INPUT.dtb | --diff BEFORE.dtb AFTER.dtb",
    )
    println(
      "Exit: 0 no covered issue/new regression; 1 issue/regression; 2 error.",
    )
    return
  }
  if args.length() == 5 && args[2] == "--diff" {
    match (read_report(args[3]), read_report(args[4])) {
      (Some(before), Some(after)) => {
        let change = @dtpowerlint.compare_power(before, after)
        println(change.to_json().stringify())
        if change.has_regressions() {
          set_exit(1)
        }
      }
      _ => set_exit(2)
    }
    return
  }
  let json = args.length() == 4 && args[2] == "--json"
  let dot = args.length() == 4 && args[2] == "--dot"
  if (args.length() != 3 && !json && !dot) ||
    (args.length() == 3 && args[2].has_prefix("--")) {
    print_error(
      "Usage: dtpowerlint [--json|--dot] INPUT.dtb | --diff BEFORE.dtb AFTER.dtb",
    )
    set_exit(2)
    return
  }
  let report = match read_report(if json || dot { args[3] } else { args[2] }) {
    Some(report) => report
    None => {
      set_exit(2)
      return
    }
  }
  if json {
    println(report.to_json().stringify())
    if report.has_issues() {
      set_exit(1)
    }
    return
  }
  if dot {
    println(report.to_dot())
    if report.has_issues() {
      set_exit(1)
    }
    return
  }
  println("Supply edges:")
  for e in report.edges {
    println("  \{e.provider} -> \{e.consumer} (\{e.property})")
  }
  let g = report.graph
  println("Dependency layers (not physical sequencing):")
  for i = 0; i < g.layers.length(); i = i + 1 {
    println("  Layer \{i}")
    for p in g.layers[i] {
      println("    \{p}")
    }
  }
  for p in g.cycle_members {
    println("CYCLE \{p}")
  }
  for p in g.blocked {
    println("CYCLE-BLOCKED \{p}")
  }
  for p in g.disabled_impact {
    println("DISABLED-UPSTREAM \{p}")
  }
  for f in report.findings {
    println("\{f.code} \{f.path}:\{f.property}")
  }
  if report.has_issues() {
    set_exit(1)
  }
}
