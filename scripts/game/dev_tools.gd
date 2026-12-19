class_name DevTools
extends RefCounted
## Testing aids for playtests: the movement readout, the Easter egg tracker and free scrap.
## Off by default so normal play shows none of it. F3 in game turns them on or off;
## launching with `-- --dev` starts with them on.

static var enabled := "--dev" in OS.get_cmdline_user_args()


static func toggle() -> void:
	enabled = not enabled
