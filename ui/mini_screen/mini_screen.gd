extends "res://ui/game_screen/keyboard_screen.gd"

var game: Mini
var checks := false
var _side := 0.0
var _origin := Vector2.ZERO
var _clue := Rect2()
var _label_at := Vector2.ZERO  ## puzzle and entry line above the grid
var _label_w := 0.0

func _finished() -> bool:
	return game.solved()

func _top_action() -> String:
	return "Next ›" if game.solved() else "Check"

func _clear() -> void:
	checks = false

func _square(i: int) -> Rect2:
	var side := _side/5
	return Rect2(_origin+Vector2(i%5,i/5)*side, Vector2.ONE*side)

func _layout_body() -> void:
	var top := bar_height()
	var h: float
	var w: float
	var m := 0.03*size.y
	var label := 1.8*Style.px(self,&"body")
	var wide_h := maxf(minf((size.y-top)*0.13,size.x*0.08),2.8*Style.px(self,&"body"))
	var wide_side := minf(size.y-top-label-wide_h-3*m,0.5*size.x-2*m)
	var wide_w := minf(maxf(wide_side,6*wide_h),0.5*size.x-2*m)
	# A phone on its side (1.6 wide or more): the left column narrows so the keys beside it reach 44 points; where
	# they cannot, the grid and clue give up room until a square is about as wide as a key (both are touch targets).
	var col := maxf(wide_side,wide_w)
	if size.x-3*m-col<keys_width(44) and size.x>=1.6*size.y:
		col = minf(col,maxf(maxf(4*wide_h,0.3127*(size.x-3*m)),size.x-3*m-keys_width(44)))
		wide_side = minf(wide_side,col)
		wide_w = col
	var keys := wide_keys(maxf(wide_side,wide_w))
	_wide = side_by_side(keys)
	if _wide:  # label, grid and clue left, keyboard right; the pair is centred
		h = wide_h
		_side = wide_side
		w = wide_w
		var total := maxf(_side,w)+m+keys.size.x
		var mid := (size.x-total)/2+maxf(_side,w)/2  # centre of the left column
		keys.position.x = mid+maxf(_side,w)/2+m
		_keys(false,keys)
		var used := label+_side+m+h
		_origin = Vector2(mid-_side/2,top+(size.y-top-used)/2+label)
		_clue = Rect2(mid-w/2,_origin.y+_side+m,w,h)
		_label_at = Vector2(mid,_origin.y-label/2)
		_label_w = maxf(_side,w)
	else:  # grid, clue and keyboard stacked; the clue's room is kept first so it never covers the grid or the keys
		var bottom := _keys()
		var available := bottom-top
		var g := 0.012*size.y
		h = maxf(minf(available*0.13,size.x*0.16),2.8*Style.px(self,&"body"))
		_side = minf(size.x*0.96,available-h-label-2*g)
		var beside := minf(available-0.9*label-1.5*g,(size.x-3*m)/2)
		if beside>1.1*_side:  # a near-square window: the clue right of the grid, both above the keys
			label *= 0.9
			_side = beside
			w = minf(size.x-3*m-_side,1.2*_side)
			h = maxf(2.8*Style.px(self,&"body"),0.3*_side)
			var left := (size.x-_side-m-w)/2
			_origin = Vector2(left,top+label+(available-label-_side)/2)
			_clue = Rect2(left+_side+m,_origin.y+(_side-h)/2,w,h)
			_label_at = Vector2(left+_side/2,_origin.y-label/2)
			_label_w = _side
		else:
			var rest := available-_side-h
			_origin = Vector2((size.x-_side)/2,top+maxf(label,rest*0.5))
			w = minf(size.x*0.96, maxf(_side,6*h))
			_clue = Rect2((size.x-w)/2,_origin.y+_side+(bottom-_origin.y-_side-h)/2,w,h)
			_label_at = Vector2(size.x/2,(top+_origin.y)/2)
			_label_w = size.x*0.92
	for i in 25:
		if game.grid[i] != "#":
			_hits.append([_square(i).grow(-0.5),i])  # neighbours never share a point
	_hits.append([Rect2(_clue.position,Vector2(h,h)),&"prev"])
	_hits.append([Rect2(_clue.end-Vector2.ONE*h,Vector2(h,h)),&"next"])

func _body() -> void:
	var line := game.cells(game.entry)
	var side := _side/5
	var done := game.solved()
	var label := "Puzzle %d  ·  %d %s" % [game.number,game.numbers[game.entry],"Across" if game.entry<game.across else "Down"]
	if done:
		label = "Solved  ·  Puzzle %d" % game.number
	elif checks:
		label = "Incorrect letters marked" if _wrong() else "All letters correct so far"
	Style.say(self,_label_at,label,minf(Style.px(self,&"body"),(_origin.y-bar_height())*0.56),Style.color(&"guess" if done else &"text"),_label_w,1,true)
	Style.box(self,Rect2(_origin,Vector2.ONE*_side).grow(2),Style.color(&"deep"),side*0.1)
	for i in 25:
		if game.grid[i]=="#":
			continue
		var r := _square(i).grow(-1)
		var current := i==game.cell
		var fill := Style.color(&"mini_active" if i in line else &"mini_cell")
		if current:
			fill = Style.color(&"mini_fill")
		var ink := Style.color(&"deep" if current else &"text")
		Style.box(self,r,fill,side*0.07)
		var n := game.starts.find(i)
		if n>=0:
			Style.text(self,r.position+Vector2.ONE*side*0.17,str(game.numbers[n]),side*0.25,ink)
		if game.letters[i]!=".":
			var wrong := checks and game.letters[i]!=game.grid[i]
			Style.letter(self,letter_at(r),game.letters[i].to_upper(),letter_px(r),ink)
			if wrong:
				draw_line(r.position+Vector2(0.15,0.87)*side,r.position+Vector2(0.8,0.87)*side,Style.color(&"conflict"),maxf(2,side*0.055))
	var h := _clue.size.y
	Style.panel(self,_clue,Style.color(&"key"),0.35*h)
	for key in [&"prev",&"next"]:
		var rect: Rect2 = _hits[-2 if key==&"prev" else -1][0]
		Style.title(self,rect.get_center(),"‹" if key==&"prev" else "›",0.65*h,Style.color(&"entry"))
	var clue := game.clue()
	Style.say(self,_clue.get_center(),clue,Style.px(self,&"body"),Style.color(&"text"),_clue.size.x-2*h,2)
	_draw_keys()

## Letter size that fills a square under its clue number.
static func letter_px(r: Rect2) -> float:
	return Style.letter_px(r.size.y,r.size.x,0.54,0.86)

static func letter_at(r: Rect2) -> Vector2:
	return r.get_center()+Vector2(0,0.05*r.size.y)

func _wrong() -> bool:
	for i in 25:
		if game.letters[i]!="." and game.letters[i]!=game.grid[i]:
			return true
	return false

func _act(action: Variant) -> void:
	checks = false
	if action is int:
		game.select(action)
	elif action is String:
		game.type_letter(action)
	elif action == &"delete":
		game.type_letter(".")
	elif action == &"shuffle":
		game.select(game.cell)
	else:
		game.select_entry(game.entry+(-1 if action==&"prev" else 1))
