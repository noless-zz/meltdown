extends RefCounted

## Whether every step of a checklist fits the board's words area (#2229, #3300), for
## the coverage tests of G5 and G6. The area has room for `text_lines` lines: the
## heading, what to do, what to look for, the mark and the tally. Anything longer
## runs into the buttons.


## "" when every step of `checklist` fits, else the first that does not.
static func problem(checklist: Checklist) -> String:
	var board: ChecklistBoard = ChecklistBoard.new()
	var found: String = board.spec.error
	var font: Font = ThemeDB.fallback_font
	var page: ChecklistPageModel = ChecklistPageModel.new(ChecklistSession.new(checklist))
	for index: int in checklist.steps.size():
		page.show_step(index)
		var tall: float = font.get_multiline_string_size("\n".join(page.page_lines(false)), HORIZONTAL_ALIGNMENT_LEFT,
			board.text_label.width, board.spec.text_font).y
		var lines: int = roundi(tall / font.get_height(board.spec.text_font))
		if lines > board.spec.text_lines and found == "":
			found = "step %s takes %d lines on the board, room for %d" % [page.current_step().id, lines,
				board.spec.text_lines]
	board.free()
	return found
