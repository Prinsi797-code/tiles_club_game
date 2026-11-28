extends Node
# Global sound singleton (autoload). Plays background music on boot and
# one-shot effects for a successful match and for placing a tile in the
# tray. Background music keeps playing across scene changes since this
# node lives outside the scene tree that gets swapped.

var bg_player: AudioStreamPlayer
var success_player: AudioStreamPlayer
var voice_player: AudioStreamPlayer
var tap_player: AudioStreamPlayer

# Paths to the actual sound files. Godot's audio players can't play .mp4
# directly, so these should point at the converted .ogg versions placed
# under res://sounds/. If a file is missing, the matching sound is
# silently skipped instead of crashing the game.
const BG_MUSIC_PATH := "res://sounds/background.mp3"
const SUCCESS_SOUND_PATH := "res://sounds/success.wav"
const TAP_SOUND_PATH := "res://sounds/tap.wav"

# Fast-match praise voice lines. Not preloaded at boot like the sounds
# above because these get added later - loaded on demand in
# play_praise_voice() instead, so they start working the moment the
# .mp3 files land in this folder, no restart/edit needed here.
const PRAISE_VOICE_PATHS := {
	"great": "res://images/voices/great.mp3",
	"amazing": "res://images/voices/amazing.mp3",
	"congratulation": "res://images/voices/congratulation.mp3",
}

func _ready():
	bg_player = AudioStreamPlayer.new()
	bg_player.bus = "Master"
	add_child(bg_player)

	success_player = AudioStreamPlayer.new()
	success_player.bus = "Master"
	add_child(success_player)

	voice_player = AudioStreamPlayer.new()
	voice_player.bus = "Master"
	add_child(voice_player)
	
	tap_player = AudioStreamPlayer.new()
	tap_player.bus = "Master"
	add_child(tap_player)
	_load_stream(tap_player, TAP_SOUND_PATH, false)

	_load_stream(bg_player, BG_MUSIC_PATH, true)
	_load_stream(success_player, SUCCESS_SOUND_PATH, false)
	
	get_tree().node_added.connect(_on_node_added)

	play_background()

func _load_stream(player: AudioStreamPlayer, path: String, loop: bool):
	if not ResourceLoader.exists(path):
		push_warning("SoundManager: missing sound file at " + path)
		return
	var stream = load(path)
	if stream == null:
		return
	if loop:
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		elif stream is AudioStreamMP3:
			stream.loop = true
		elif "loop_mode" in stream:
			stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	player.stream = stream

func _on_node_added(node: Node):
	if node is BaseButton and not node.button_down.is_connected(play_tap):
		node.button_down.connect(play_tap)


func play_tap():
	if not GameData.sfx_on:
		return
	if tap_player and tap_player.stream:
		tap_player.stop()
		tap_player.play()
		
func play_background():
	if not GameData.music_on:
		return
	if bg_player and bg_player.stream and not bg_player.playing:
		bg_player.play()


func stop_background():
	if bg_player:
		bg_player.stop()


# Re-apply the saved switches whenever the app comes back to the
# foreground (Android / iOS can restart or silence audio on resume), so
# "music off" stays off and "music on" keeps playing.
func apply_settings():
	if GameData.music_on:
		play_background()
	else:
		stop_background()
	if not GameData.sfx_on:
		stop_effects()


func _notification(what):
	if what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		apply_settings()


func set_music_enabled(enabled: bool):
	GameData.music_on = enabled
	GameData.save_game()
	if enabled:
		play_background()
	else:
		stop_background()


func set_sfx_enabled(enabled: bool):
	GameData.sfx_on = enabled
	GameData.save_game()
	# Turning sound OFF must cut whatever effect is playing right now
	# (e.g. the 3-tile match sound), not just block future ones.
	if not enabled:
		stop_effects()


func stop_effects():
	for p in [success_player, voice_player, tap_player]:
		if p:
			p.stop()


func set_vibration_enabled(enabled: bool):
	GameData.vibration_on = enabled
	GameData.save_game()
	if enabled:
		vibrate(40)   # tiny buzz so the player feels it is on


# The ONE place that triggers haptics - every caller goes through here so
# the Vibration switch in Settings really turns all of them off.
func vibrate(ms: int = 40):
	if not GameData.vibration_on:
		return
	if OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


func play_success():
	if not GameData.sfx_on:
		return
	if success_player and success_player.stream:
		success_player.stop()
		success_player.play()


func stop_success():
	if success_player:
		success_player.stop()


func play_block():
	if not GameData.sfx_on:
		return


# tier is one of PRAISE_VOICE_PATHS's keys: "great" / "amazing" /
# "congratulation". Loaded on demand (not at _ready) so the voice
# lines start playing as soon as the .mp3 files are dropped into
# images/voices/, without needing a fresh export/restart of this
# singleton. Missing files are skipped quietly, same as every other
# sound in this file.
func play_praise_voice(tier: String):
	if not GameData.sfx_on:
		return
	var path = PRAISE_VOICE_PATHS.get(tier, "")
	if path == "" or not ResourceLoader.exists(path):
		return
	var stream = load(path)
	if stream == null:
		return
	voice_player.stop()
	voice_player.stream = stream
	voice_player.play()
