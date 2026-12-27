extends Node
## Round 43 — `--audit`: полный отчёт контент-аудита в консоль.
##
##   godot --headless --path godot -- --audit
##
## Код выхода 1, если аудит нашёл ошибки. Отчёт печатается целиком (а не только
## сводкой), потому что CI кладёт его в `.ci/audit-report.txt` и читать его
## приходится по логу, без веб-интерфейса.

const ContentAudit = preload("res://scripts/dev/ContentAudit.gd")


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var started := Time.get_ticks_msec()
	var report: Dictionary = ContentAudit.run(true)
	var elapsed := Time.get_ticks_msec() - started
	print("--- content audit ---")
	print(ContentAudit.format_text(report, true))
	print("=== audit: %d checks, %d errors, %d warnings, %d ms ===" % [
		int(report["checks"]), int(report["errors"]), int(report["warnings"]), elapsed])
	var failed := int(report["errors"]) > 0
	print("AUDIT FAILED" if failed else "AUDIT PASSED")
	get_tree().quit(1 if failed else 0)
