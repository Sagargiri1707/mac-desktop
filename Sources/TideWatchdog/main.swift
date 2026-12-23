import Foundation
import TideSystem

// Outlive the terminal or session that started Tide.
setsid()
signal(SIGHUP, SIG_IGN)
exit(Watchdog.run(arguments: CommandLine.arguments) ? 0 : 64)
