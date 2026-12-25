extends Node
# Autoload named "Sound". Plays the sound effects and the music.
# To change a sound, replace its file in res://sounds/ with one of the same name.

const FOLDER = "res://sounds/"
const SFX = ["punch", "break", "jump", "hurt", "place"]
const VOICES = 6              # how many effects can overlap
const SFX_VOLUME_DB = -6.0
const MUSIC_VOLUME_DB = -14.0

var streams = {}
var voices = []
var next_voice = 0
var music: AudioStreamPlayer

func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in SFX:
		var path = FOLDER + id + ".wav"
		if ResourceLoader.exists(path):
			streams[id] = load(path)
	for i in VOICES:
		var voice = AudioStreamPlayer.new()
		voice.volume_db = SFX_VOLUME_DB
		add_child(voice)
		voices.append(voice)
	start_music()
	apply_volume()
	Save.settings_changed.connect(apply_volume)

# Volume sliders in Settings (0 = silent, 1 = the volume set above)
func apply_volume():
	for voice in voices:
		voice.volume_db = SFX_VOLUME_DB + linear_to_db(max(float(Save.setting("effects")), 0.0001))
	if music:
		music.volume_db = MUSIC_VOLUME_DB + linear_to_db(max(float(Save.setting("music")), 0.0001))

# Plays res://sounds/music.ogg or music.mp3 on a loop, on every screen
func start_music():
	for type in ["ogg", "mp3"]:
		var path = FOLDER + "music." + type
		if ResourceLoader.exists(path):
			music = AudioStreamPlayer.new()
			music.stream = load(path)
			music.stream.loop = true
			music.volume_db = MUSIC_VOLUME_DB
			add_child(music)
			music.play()
			return

func play(id):
	if not streams.has(id):
		return
	var voice = voices[next_voice]
	next_voice = (next_voice + 1) % VOICES
	voice.stream = streams[id]
	voice.pitch_scale = randf_range(0.94, 1.06)    # so repeats don't sound identical
	voice.play()
