@tool
extends EditorExportPlugin
## Adds TapTap's official TapSDK (login + 实名认证/防沉迷) to Android presets that tick
## "taptap_gate/enabled", and nothing to presets that leave it off:
##   - the plugin AAR (bin/, built from ../android_plugin) and the TapSDK Maven dependencies,
##   - the "taptap" feature tag, which scripts/game/store_gate.gd checks,
##   - the Client ID / Client Token as manifest <meta-data>, read from the environment
##     variables OCTOPUS_TAPTAP_EXPORT_CLIENT_ID / OCTOPUS_TAPTAP_EXPORT_CLIENT_TOKEN
##     at export time (build_apk.sh sets them
##     from a file outside the repo), so they never land in git.
## The TapTap preset needs gradle_build/use_gradle_build=true.

const OPTION := "taptap_gate/enabled"
const TAPSDK_VERSION := "4.11.1"  # keep in step with android_plugin/build.gradle
const META_ID := "com.johnz.octochain.taptapgate.CLIENT_ID"
const META_TOKEN := "com.johnz.octochain.taptapgate.CLIENT_TOKEN"


func _get_name() -> String:
	return "TapTapGate"


func _supports_platform(platform: EditorExportPlatform) -> bool:
	return platform is EditorExportPlatformAndroid


func _get_export_options(platform: EditorExportPlatform) -> Array[Dictionary]:
	if not platform is EditorExportPlatformAndroid:
		return []
	return [{
		"option": {"name": OPTION, "type": TYPE_BOOL},
		"default_value": false,
	}]


func _get_export_option_warning(platform: EditorExportPlatform, option: String) -> String:
	if option == OPTION and _enabled() and not get_option("gradle_build/use_gradle_build"):
		return "TapTap Gate needs gradle_build/use_gradle_build turned on."
	return ""


func _get_export_features(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	return PackedStringArray(["taptap"]) if _enabled() else PackedStringArray()


func _get_android_libraries(_platform: EditorExportPlatform, debug: bool) -> PackedStringArray:
	if not _enabled():
		return PackedStringArray()
	# relative to res://addons/
	return PackedStringArray(["taptap_gate/bin/taptap_gate-%s.aar" % ("debug" if debug else "release")])


func _get_android_dependencies(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
	if not _enabled():
		return PackedStringArray()
	return PackedStringArray([
		"com.taptap.sdk:tap-core:" + TAPSDK_VERSION,
		"com.taptap.sdk:tap-login:" + TAPSDK_VERSION,
		"com.taptap.sdk:tap-compliance:" + TAPSDK_VERSION,
	])


func _get_android_manifest_application_element_contents(_platform: EditorExportPlatform, _debug: bool) -> String:
	if not _enabled():
		return ""
	var id := OS.get_environment("OCTOPUS_TAPTAP_EXPORT_CLIENT_ID")
	var token := OS.get_environment("OCTOPUS_TAPTAP_EXPORT_CLIENT_TOKEN")
	if id == "" or token == "":
		push_warning("TapTap Gate: export credentials are not set; the game will show a configuration error.")
	return '<meta-data android:name="%s" android:value="%s" />\n<meta-data android:name="%s" android:value="%s" />\n' % [
		META_ID, id.xml_escape(), META_TOKEN, token.xml_escape()]


func _enabled() -> bool:
	return bool(get_option(OPTION))
