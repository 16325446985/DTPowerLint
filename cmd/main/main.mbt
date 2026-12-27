///|
#external
type InputResult

///|
extern "js" fn load_input(filename : String) -> InputResult =
  #| (filename) => {
  #|   const fs = require("node:fs");
  #|   try {
  #|     const stat = fs.statSync(filename);
  #|     if (!stat.isFile() || stat.size > 16 * 1024 * 1024) {
  #|        return ["expected regular DTB file (max 16 MiB)", new Uint8Array()];
  #|     }
  #|     const bytes = fs.readFileSync(filename);
  #|     if (bytes.length > 16 * 1024 * 1024) {
  #|        return ["input size changed", new Uint8Array()];
  #|     }
  #|     return ["", bytes];
  #|   } catch(e) { return [String(e.message), new Uint8Array()]; }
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
  if args.length() != 3 && !json && !dot {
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
