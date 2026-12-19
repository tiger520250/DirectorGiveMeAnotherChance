extends "res://workshop/core/library.gd"
## Read-only sources for catalogue, copying and migration checks only.
const BUILTINS := [
	"res://checks/support/fixtures/last_cup.json",
	"res://checks/support/fixtures/station.json",
	"res://checks/support/fixtures/welcome.json",
	"res://checks/support/fixtures/duet.json",
	"res://checks/support/fixtures/porters.json",
	"res://checks/support/fixtures/toast.json",
	"res://checks/support/fixtures/telegram.json",
	"res://checks/support/fixtures/encore.json",
	"res://checks/support/fixtures/silent_ball.json",
	"res://checks/support/fixtures/midnight_ball.json",
	"res://checks/support/fixtures/doorstep.json",
	"res://checks/support/fixtures/satchel.json",
	"res://checks/support/fixtures/last_train.json",
	"res://checks/support/fixtures/last_letter.json",
	"res://checks/support/fixtures/proposal.json",
	"res://checks/support/fixtures/under_the_beam.json",
	"res://checks/support/fixtures/obstacle_race.json",
	"res://checks/support/fixtures/applause.json",
]

func _files() -> PackedStringArray:
	var files:=PackedStringArray(BUILTINS)
	files.append_array(super._files())
	return files
