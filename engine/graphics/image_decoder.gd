class_name TinselImageDecoder
extends RefCounted

## Decodes a Tinsel 1 (PC) image into a Godot Image.
##
## Source: ScummVM engines/tinsel/graphics.cpp, WrtNonZero() and DrawObject().
##
## An image is a grid of 4x4 pixel blocks. The image's bitmap handle points at
## a table of little-endian int16 block indexes, one per block, row by row,
## ((width+3)/4) per row. The pixel data for blocks lives in a separate table
## of 16-byte blocks (4x4 palette indexes). Its position is read from the
## FILE that holds the bitmap: u32 at 0x10 = "charBase" (byte offset of the
## block table), u32 at 0x14 = "transOffset" (that is where DrawObject reads
## them: p + 0x10, p + 0x14, with p the start of the file).
##
## For each block index i:
##   i >= 0  : opaque block, 16 bytes at charBase + (i << 4), every pixel drawn
##   i <  0  : i &= 0x7FFF; i == 0 -> block skipped (transparent);
##             otherwise 16 bytes at charBase + ((transOffset + i) << 4),
##             pixels with value 0 are skipped.
##
## Palette: stored entry j is displayed at DAC index j + 1; index 0 is the
## background colour (black here). Pixel value v therefore maps to
## colors[v - 1], and 0 maps to black.
##
## NOT handled: horizontal/vertical flips, clipping, translucent/constant
## draw modes, and actual palette-queue behaviour (fades, palette changes).

class Result extends RefCounted:
	var image: Image
	## Block references that fell outside the file and were drawn as nothing.
	var bad_blocks: int = 0
	## Pixels whose index was beyond the palette's colour count.
	var pixels_past_palette: int = 0
	## Highest and lowest non-zero raw pixel value drawn (0 / 255 if none).
	var max_index: int = 0
	var min_index: int = 255

static func decode(rm: TinselResourceManager, header: TinselStructs.ImageHeader, palette: TinselStructs.Palette) -> Result:
	var width := header.width
	var height := header.height
	if width <= 0 or height <= 0:
		rm.errors.append("image has empty size %dx%d" % [width, height])
		return null

	var file_index := TinselHandleTable.handle_index(header.bits_handle)
	var bits_offset := TinselHandleTable.handle_offset(header.bits_handle)
	var data := rm.get_file_bytes(file_index)
	if data.size() < 0x18:
		rm.errors.append("bitmap file %d too small to hold charBase/transOffset" % file_index)
		return null
	var char_base := data.decode_u32(0x10)
	var trans_offset := data.decode_u32(0x14)

	var blocks_x := (width + 3) >> 2
	var blocks_y := (height + 3) >> 2
	if bits_offset + blocks_x * blocks_y * 2 > data.size():
		rm.errors.append("bitmap block table (%d bytes at %d) runs past file %d (%d bytes)" % [blocks_x * blocks_y * 2, bits_offset, file_index, data.size()])
		return null

	# Pixel value -> RGB lookup (256 entries). Index 0 = black.
	var lut := PackedByteArray()
	lut.resize(256 * 3)
	lut.fill(0)
	for j in palette.colors.size():
		var v := j + 1
		if v > 255:
			break
		var c := palette.colors[j]
		lut[v * 3] = c.r8
		lut[v * 3 + 1] = c.g8
		lut[v * 3 + 2] = c.b8

	var result := Result.new()
	var shade_mallet: bool = header.bits_handle == TinselAdditions.MALLET_BITS and TinselAdditions.on(TinselAdditions.MALLET_COLOUR)
	var raw := PackedByteArray() # each pixel's palette index, kept only for the mallet addition
	if shade_mallet:
		raw.resize(width * height)
	var pixels := PackedByteArray()
	pixels.resize(width * height * 4)
	pixels.fill(0) # fully transparent

	for by in blocks_y:
		for bx in blocks_x:
			var index := data.decode_s16(bits_offset + 2 * (by * blocks_x + bx))
			var transparent := false
			var base: int
			if index >= 0:
				base = char_base + (index << 4)
			else:
				index &= 0x7FFF
				if index == 0:
					continue
				transparent = true
				base = char_base + ((trans_offset + index) << 4)
			if base + 16 > data.size():
				result.bad_blocks += 1
				continue
			for yy in 4:
				var y := by * 4 + yy
				if y >= height:
					break
				for xx in 4:
					var x := bx * 4 + xx
					if x >= width:
						break
					var v := data[base + yy * 4 + xx]
					if transparent and v == 0:
						continue
					if v > result.max_index:
						result.max_index = v
					if v != 0 and v < result.min_index:
						result.min_index = v
					if v > palette.colors.size():
						result.pixels_past_palette += 1
					var o := (y * width + x) * 4
					pixels[o] = lut[v * 3]
					pixels[o + 1] = lut[v * 3 + 1]
					pixels[o + 2] = lut[v * 3 + 2]
					pixels[o + 3] = 255
					if shade_mallet:
						raw[y * width + x] = v

	if shade_mallet:
		TinselAdditions.shade_mallet(rm, width, height, pixels, raw, lut)
	result.image = Image.create_from_data(width, height, false, Image.FORMAT_RGBA8, pixels)
	return result
