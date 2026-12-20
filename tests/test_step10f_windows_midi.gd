extends SceneTree
## Step 10f: Windows MIDI output detection and pass-through.
var fails := 0
var checks := 0

func check(condition: bool, message: String) -> void:
    checks += 1
    if not condition:
        fails += 1
        print("FAIL: ", message)

func _initialize() -> void:
    if not OS.has_feature("windows"):
        print("SKIP: Windows MIDI test must run on Windows.")
        quit(0)
        return

    check(TinselWindowsMidiSynth.extension_available(), "native Windows MIDI extension class is registered")
    if not TinselWindowsMidiSynth.extension_available():
        print("FAIL: rebuild and install the updated native extension first.")
        quit(1)
        return

    var devices := TinselWindowsMidiSynth.output_devices()
    print("Windows MIDI output devices:")
    var found := false
    for item in devices:
        print("  [%d] %s" % [int(item["id"]), str(item["name"])])
        if str(item["name"]).to_lower().contains("microsoft gs wavetable synth"):
            found = true
    check(found, "Microsoft GS Wavetable Synth is present in WinMM output devices")

    var result := TinselWindowsMidiSynth.create()
    check(result["state"] == "ready", "Microsoft GS Wavetable Synth opens: %s" % result["message"])
    if result["state"] == "ready":
        var synth: TinselWindowsMidiSynth = result["synth"]
        check(synth.device.is_open(), "opened device reports is_open")
        # Send All Notes Off on every channel, then close cleanly.
        synth.device.all_notes_off()
        synth.device.close_device()
        check(not synth.device.is_open(), "device closes cleanly")

    print("step10f: %d checks, %d failed" % [checks, fails])
    quit(0 if fails == 0 else 1)
