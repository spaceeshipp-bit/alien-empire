extends Logger
## Counts script errors. One stops the function it's in and nothing else, so a test run could
## skip half its checks and still pass: every test run that adds this fails on any.

var count: int = 0


func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _editor: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
	if type == ERROR_TYPE_SCRIPT:
		count += 1
