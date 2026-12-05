import Foundation
import IslandCore

// cornerstone-island: drives the running island from scripts, with the same verbs as the Omarchy island.
let args = Array(CommandLine.arguments.dropFirst())
if args.isEmpty || ["help", "-h", "--help"].contains(args[0]) {
    print("""
    cornerstone-island toast <title> [body] [icon] [color]
    cornerstone-island activity <id> '{"title":"Building","subtitle":"","progress":0.4,"value":"","icon":"hammer","color":"green","ttl":600}'
    cornerstone-island endActivity <id> [message]
    cornerstone-island timer <25m|90s|1h30m|10:00> [label]     timer toggle|cancel
    cornerstone-island stopwatch start|pause|toggle|reset
    cornerstone-island expand|collapse|toggle|showPlayer|calendar
    cornerstone-island jarvis listen|ask <text>|stop|reset|wake on|off|toggle|tts on|off|toggle
    cornerstone-island set <setting> <value>     get <setting>     settings
    cornerstone-island state
    cornerstone-island demo <kind>     quit
    Icons are SF Symbol names. Colors: accent, green, orange, red, blue, purple.
    """)
    exit(0)
}
guard let reply = LocalSocket.send(args) else {
    FileHandle.standardError.write(Data("Cornerstone Island is not running.\n".utf8))
    exit(1)
}
print(reply)
exit(reply.hasPrefix("error") ? 2 : 0)
