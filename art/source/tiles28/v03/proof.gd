extends SceneTree

const SOURCE = "res://art/source/tiles28/v03/"
const OUTPUT = "res://.work/tile28-v03/"
const SLOTS = [20,21,25,26,0,11,15,18,2,6]
const ATLAS = "res://assets/models/mahjong/tile28.png"

func _initialize():
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var sheet := Image.create(1920,1024,false,Image.FORMAT_RGB8)
	var board := Image.create(1280,720,false,Image.FORMAT_RGBA8)
	board.fill(Color("173c32"))
	sheet.fill(Color("183d32"))
	var atlas := Image.new()
	assert(atlas.load_png_from_buffer(FileAccess.get_file_as_bytes(ATLAS)) == OK)
	var old := atlas.duplicate() as Image
	var seen := []
	for file in DirAccess.get_files_at(SOURCE):
		if not file.ends_with(".svg"):
			continue
		var slot := file.left(2).to_int()
		var index := SLOTS.find(slot)
		assert(index >= 0 and not seen.has(slot))
		seen.append(slot)
		var raw := FileAccess.get_file_as_string(SOURCE+file)
		var card := Image.new()
		var design := raw.replace('viewBox="0 0 120 160">','viewBox="-4 -4 128 170"><rect x="0" y="2" width="120" height="160" rx="10" fill="#0c241f"/><rect width="120" height="160" rx="10" fill="#fffef9"/>')
		assert(card.load_svg_from_string(design)==OK)
		card.resize(240,320,Image.INTERPOLATE_LANCZOS)
		board.blend_rect(card,Rect2i(0,0,240,320),Vector2i(40+index%5*240,40+index/5*320))
		assert(board.get_pixel(80+index%5*240,65+index/5*320).r > .9)
		var image := Image.new()
		assert(image.load_svg_from_string(raw) == OK)
		assert(image.get_size() == Vector2i(768,1024))
		assert(image.get_used_rect().grow(8).intersection(Rect2i(0,0,768,1024)) == image.get_used_rect().grow(8))
		var face := Image.create(768,1024,false,Image.FORMAT_RGBA8)
		face.fill(Color("fffef9"))
		face.blend_rect(image,Rect2i(0,0,768,1024),Vector2i.ZERO)
		face.resize(384,512,Image.INTERPOLATE_LANCZOS)
		face.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(face,Rect2i(0,0,384,512),Vector2i(index%5*384,index/5*512))
		face.resize(120,160,Image.INTERPOLATE_LANCZOS)
		var pos := Vector2i(slot%8*128,slot/8*168)
		atlas.fill_rect(Rect2i(pos,Vector2i(128,168)),Color("fffef9"))
		atlas.blit_rect(face,Rect2i(0,0,120,160),pos+Vector2i(4,4))
	assert(seen.size()==10)
	for slot in 32:
		var rect := Rect2i(slot%8*128,slot/8*168,128,168)
		assert((old.get_region(rect).get_data()!=atlas.get_region(rect).get_data())==SLOTS.has(slot))
	assert(sheet.save_png(OUTPUT+"faces.png")==OK)
	assert(board.save_png(OUTPUT+"board.png")==OK)
	assert(atlas.save_png(OUTPUT+"tile28.png")==OK)
	print("PASS 10 SVG, 768x1024, 10 changed slots, 22 unchanged")
	quit()
