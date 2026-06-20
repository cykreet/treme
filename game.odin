package game

import "core:math"
import "core:fmt"
import "core:math/linalg"
import rl "vendor:raylib"

RESOURCES_DIR		:: "resources"
SHADERS_DIR			:: RESOURCES_DIR + "/shaders"

TEXTURES_SIZE		:: 20
ENTITIES_SIZE		:: 100
SHADERS_SIZE		:: 5

SPRITE_SCALE		:: 5.0
GRID_SIZE_X			:: 20
GRID_SIZE_Y			:: 10
GRID_CELL_SIZE		:: 16 * SPRITE_SCALE // sprites are 16x16, could have a variable for this
GRID_X_MAX			:: GRID_CELL_SIZE * GRID_SIZE_X
GRID_Y_MAX			:: GRID_CELL_SIZE * GRID_SIZE_Y

BACKGROUND 			:: rl.Color {16, 16, 15, 255}

MOVE_SPEED			:: 30.0

Position :: struct {
	position: [2]int,
	visual_position: rl.Vector2, // should probably move a lot of this out to SoA
}

Texture :: struct {
	texture: ^rl.Texture,
	frame_rec: rl.Rectangle,
	frame: i32,
	origin: rl.Vector2,

	width: f32,
	height: f32,
	// rotation: f32
}

Entity :: struct {
	using p: Position,
	using t: Texture,

	moving: bool
}

MoveDirection :: enum {
	Up,
	Down,
	Left,
	Right
}

Arena :: struct {
	previous_time	: f64,
	current_time	: f64,
	delta_time		: f64,
	update_draw_time: f64,
	// fixed frame rates?
	// wait_time		: f64,

	textures		: [TEXTURES_SIZE]rl.Texture,
	entities		: [ENTITIES_SIZE]Entity,
	shaders			: [SHADERS_SIZE]rl.Shader,
	textures_count	: int,
	entities_count	: int,
	shaders_count	: int,

	player			: ^Entity,
	render_tex		: rl.RenderTexture2D,

	run				: bool,
}

a: ^Arena

load_texture :: proc(texture_path: cstring) -> ^rl.Texture {
	if a.textures_count >= TEXTURES_SIZE {
		fmt.printfln("Max texture count reached (%i), cannot load additional texture: %s.", TEXTURES_SIZE, texture_path)
		return nil;
	}

	index := a.textures_count - 1 if a.textures_count > 0 else 0
	a.textures[index] = rl.LoadTexture(fmt.ctprintf("%s/%s", RESOURCES_DIR, texture_path))
	a.textures_count += 1;
	return &a.textures[index]
}

load_shader :: proc(shader_path: cstring) -> rl.Shader {
	return rl.LoadShader(nil, fmt.ctprintf("%s/%s", SHADERS_DIR, shader_path))
}

store_shader :: proc(shader: rl.Shader) -> ^rl.Shader {
	if a.shaders_count >= SHADERS_SIZE {
		fmt.printfln("Max shader count reached (%i), cannot load additional shader: %s.", SHADERS_SIZE, shader.id)
		return nil;
	}

	index := a.shaders_count - 1 if a.shaders_count > 0 else 0
	a.shaders[index] = shader
	a.shaders_count += 1;
	return &a.shaders[index]
}

@(export)
game_init_window :: proc() {
	rl.SetConfigFlags({ .WINDOW_RESIZABLE })	
	rl.InitWindow(1280, 720, "main")
	rl.SetWindowPosition(200, 0)
	rl.SetTargetFPS(144)
	// rl.SetExitKey(nil)
}

@(export)
game_init :: proc() {
	a = new(Arena)
	a^ = Arena {
		run = true,
		entities_count = 0,
		textures_count = 0,
	}

	texture_crown := load_texture("plants/crown/crown.png")

	frame_width := texture_crown.width
	frame_height := texture_crown.height / 4 // depends on sprite count (for sprite sheets)

	shader_outline := load_shader("outline.frag.glsl")

	outline_size: f32 = 1.0
	outline_colour := [4]f32 {1.0, .0, .0, 1.0}
	texture_size := [2]f32 {f32(frame_width), f32(frame_height)} 

	outline_size_loc := rl.GetShaderLocation(shader_outline, "outlineSize")
	outline_colour_loc := rl.GetShaderLocation(shader_outline, "outlineColor")
	texture_size_loc := rl.GetShaderLocation(shader_outline, "textureSize")

	rl.SetShaderValue(shader_outline, outline_size_loc, &outline_size, rl.ShaderUniformDataType.FLOAT)
	rl.SetShaderValue(shader_outline, outline_colour_loc, &outline_colour, rl.ShaderUniformDataType.VEC4)
	rl.SetShaderValue(shader_outline, texture_size_loc, &texture_size, rl.ShaderUniformDataType.VEC2)

	store_shader(shader_outline)

	player := Entity {
		texture = texture_crown,
		position = { 1, 1 },
		visual_position = grid_to_world({ 1, 1 }),
		frame_rec = { .0, .0, f32(frame_width), f32(frame_height) },
		width = f32(frame_width) * SPRITE_SCALE,
		height = f32(frame_height) * SPRITE_SCALE,
		// set origin of player texture to center of texture
		origin = { f32(frame_width), f32(frame_height) }
	}

	a.entities[0] = player
	a.player = &a.entities[0]
	
	// todo: don't want this specifically for the player
	a.render_tex = rl.LoadRenderTexture(frame_width + 2, frame_height + 2)
}

game_camera :: proc() -> rl.Camera2D {
	return {
		zoom = 1.0,
	}
}

grid_to_world :: proc(grid_pos: [2]int) -> [2]f32 {
	return {
		f32(grid_pos.x) * GRID_CELL_SIZE,
		f32(grid_pos.y) * GRID_CELL_SIZE,
	}
}

world_to_grid :: proc(world_pos: [2]f32) -> [2]int {
	return {
		int(math.floor(world_pos.x / GRID_CELL_SIZE)),
		int(math.floor(world_pos.y / GRID_CELL_SIZE))
	}
}

// move_entity :: proc(entity: ^Entity, new_pos: [2]int) {
		
// }

move_entity_direction :: proc(entity: ^Entity, direction: MoveDirection) {
	switch direction {
	case .Up:
		delta := [2]int { 0, -1 }
		entity.position = entity.position + delta
	case .Down:
		delta := [2]int { 0, 1 }
		entity.position = entity.position + delta
	case .Left:
		delta := [2]int { -1, 0 }
		entity.position = entity.position + delta
	case .Right:
		delta := [2]int { 1, 0 }
		entity.position = entity.position + delta
	}
}

update :: proc() {
	if rl.IsKeyDown(.ESCAPE) do a.run = false

	// todo: does not currently support diagonals
	if !a.player.moving {
		if rl.IsKeyDown(.W) {
			a.player.moving = true
			move_entity_direction(a.player, MoveDirection.Up)
		} else if rl.IsKeyDown(.S) {
			a.player.moving = true
			move_entity_direction(a.player, MoveDirection.Down)
		} else if rl.IsKeyDown(.A) {
			a.player.moving = true
			move_entity_direction(a.player, MoveDirection.Left)
		} else if rl.IsKeyDown(.D) {
			a.player.moving = true
			move_entity_direction(a.player, MoveDirection.Right)
		}
	}

	// todo: this should also be more generic to entities 
	if a.player.moving {
		// lerp between current and target positions
		target_grid_pos := grid_to_world(a.player.position)
		t: f32 = 1.0 - linalg.exp(-MOVE_SPEED * f32(a.delta_time))
		
		pos_diff := target_grid_pos - a.player.visual_position
		diff_length := math.sqrt(math.pow(pos_diff.x, 2) + math.pow(pos_diff.y, 2))

		if diff_length <= .1 {
			a.player.moving = false
			a.player.visual_position = target_grid_pos	
		} else {
			a.player.visual_position = a.player.visual_position + pos_diff * t
		}
	}

	rl.BeginTextureMode(a.render_tex)
	rl.ClearBackground(rl.BLANK)

	source	:= a.player.frame_rec
	dest	:= rl.Rectangle { .0, .0, a.player.frame_rec.width, a.player.frame_rec.height }

	rl.DrawTexturePro(a.player.texture^, source, dest, rl.Vector2 {}, .0, rl.WHITE)
	rl.EndTextureMode()
}

draw :: proc() {
	rl.BeginDrawing()
	rl.ClearBackground(BACKGROUND)

	rl.BeginMode2D(game_camera())

	for x: i32 = 0; x <= GRID_X_MAX; x += GRID_CELL_SIZE * 4 {
		rl.DrawLine(x, 0, x, GRID_Y_MAX, rl.RED)
		rl.DrawLine(x + GRID_CELL_SIZE, 0, x + GRID_CELL_SIZE, GRID_Y_MAX, rl.RED)
		rl.DrawLine(x + (GRID_CELL_SIZE * 2), 0, x + (GRID_CELL_SIZE * 2), GRID_Y_MAX, rl.RED)
		rl.DrawLine(x + (GRID_CELL_SIZE * 3), 0, x + (GRID_CELL_SIZE * 3), GRID_Y_MAX, rl.RED)
	}

	for y: i32 = 0; y <= GRID_Y_MAX; y += GRID_CELL_SIZE * 4 {
		rl.DrawLine(0, y, GRID_X_MAX, y, rl.RED)
		rl.DrawLine(0, y + GRID_CELL_SIZE, GRID_X_MAX, y + GRID_CELL_SIZE, rl.RED)
		rl.DrawLine(0, y + (GRID_CELL_SIZE * 2), GRID_X_MAX, y + (GRID_CELL_SIZE * 2), rl.RED)
		rl.DrawLine(0, y + (GRID_CELL_SIZE * 3), GRID_X_MAX, y + (GRID_CELL_SIZE * 3), rl.RED)
	}

	dest_rec := rl.Rectangle {
		x = a.player.visual_position.x,
		y = a.player.visual_position.y,
		width = a.player.width,
		height = a.player.height
	}

	shader_outline := a.shaders[0]
	rl.BeginShaderMode(shader_outline)
	source_flipped := rl.Rectangle { .0, .0, a.player.frame_rec.width, -a.player.frame_rec.height }
	// rl.DrawTexturePro(a.player.texture^, a.player.frame_rec, dest_rec, a.player.origin, .0, rl.WHITE)
	rl.DrawTexturePro(
		a.render_tex.texture,
		source_flipped,
		dest_rec,
		a.player.origin,
		.0,
		rl.WHITE
	)
	rl.EndShaderMode()

	if a.delta_time != 0 {
		rl.DrawText(rl.TextFormat("%i", int(1.0 / a.delta_time)), 10, 10, 20, rl.WHITE)
	}

	rl.DrawText(rl.TextFormat("grid: %i", a.player.position), 10, 30, 20, rl.WHITE)
	rl.DrawText(rl.TextFormat("world pos: %f", a.player.visual_position), 10, 50, 20, rl.WHITE)

	rl.DrawCircle(i32(dest_rec.x), i32(dest_rec.y), 5.0, rl.GREEN)

	rl.EndMode2D()
	rl.EndDrawing()
}

post_draw :: proc() {
	a.current_time = rl.GetTime()	
	a.update_draw_time = a.current_time - a.previous_time
	a.delta_time = a.update_draw_time
	a.previous_time = a.current_time
}

@(export)
game_update :: proc() {
	update()
	draw()
	post_draw()

	free_all(context.temp_allocator)
}

@(export)
game_shutdown :: proc() {
	free(a)
}

@(export)
game_shutdown_window :: proc() {
	rl.CloseWindow()
}

@(export)
game_memory :: proc() -> rawptr {
	return a
}

@(export)
game_memory_size :: proc() -> int {
	return size_of(Arena)
}

@(export)
game_hot_reloaded :: proc(mem: rawptr) {
	a = (^Arena)(mem)
}

// @(export)
// game_force_reload :: proc() -> bool {
// 	return rl.IsKeyPressed(.F5)
// }

// @(export)
// game_force_restart :: proc() -> bool {
// 	return rl.IsKeyPressed(.F6)
// }
