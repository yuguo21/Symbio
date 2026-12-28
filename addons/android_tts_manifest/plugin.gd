@tool
extends EditorPlugin
## 让 Android 11+ 的 Gradle 构建生成的 AndroidManifest.xml 带上 TTS 引擎可见性声明。
## 没有 <queries><intent><action android:name="android.intent.action.TTS_SERVICE" /></intent></queries>
## 时，targetSdk 30+ 的应用调用 TextToSpeech 可能初始化失败，读屏/朗读会一直“无语音”。

var _export_plugin: AndroidTTSExportPlugin

func _enter_tree() -> void:
	_export_plugin = AndroidTTSExportPlugin.new()
	add_export_plugin(_export_plugin)

func _exit_tree() -> void:
	if _export_plugin != null:
		remove_export_plugin(_export_plugin)
		_export_plugin = null

class AndroidTTSExportPlugin extends EditorExportPlugin:
	func _get_name() -> String:
		return "AndroidTTSManifest"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	func _get_android_manifest_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
		return "<queries>\n\t\t<intent>\n\t\t\t<action android:name=\"android.intent.action.TTS_SERVICE\" />\n\t\t</intent>\n\t</queries>"
