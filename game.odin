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
	grid_pos: [2]int,
	world_pos: rl.Vector2, // should probably move a lot of this out to SoA
}

Texture :: struct {
	texture: ^rl.Texture,
	render_tex: rl.RenderTexture2D,
	frame_rec: rl.Rectangle,
	frame: i32,
	origin: rl.Vector2,

	width: f32,
	height: f32,
	// rotation: f32
}

Entity :: struct {
	id: int,
	moving: bool,
	using p: Position,
	using t: Texture,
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

	camera			: rl.Camera2D,

	textures		: [TEXTURES_SIZE]rl.Texture,
	entities		: [ENTITIES_SIZE]Entity,
	shaders			: [SHADERS_SIZE]rl.Shader,
	textures_count	: int,
	entities_count	: int,
	shaders_count	: int,

	entities_by_id	: map[int]^Entity,
	grid_occupancy	: map[[2]int]int,
	player			: ^Entity,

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

register_entity :: proc(entity: Entity) -> ^Entity {
	entity := entity

	initial_count := a.entities_count
	new_count := a.entities_count + 1
	entity.id = new_count

	a.entities[initial_count] = entity
	a.entities_count = new_count
	a.entities_by_id[entity.id] = &a.entities[initial_count]

	// todo: should probably move this out to somewhere else
	a.grid_occupancy[entity.grid_pos] = entity.id

	fmt.printfln("registered entity with id %i", entity.id)
	return &a.entities[initial_count]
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
		camera = rl.Camera2D { zoom = 1.0 }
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
		render_tex = rl.LoadRenderTexture(frame_width + 2, frame_height + 2),
		grid_pos = { 1, 1 },
		world_pos = grid_to_world({ 1, 1 }),
		frame_rec = { .0, .0, f32(frame_width), f32(frame_height) },
		width = f32(frame_width) * SPRITE_SCALE,
		height = f32(frame_height) * SPRITE_SCALE,
		origin = { .0, .0 }
	}

	player_entity := register_entity(player)
	a.player = player_entity

	// duplicate player entity for testing
	test_entity := player_entity^
	test_entity.grid_pos.x += 1
	test_entity.world_pos = grid_to_world(test_entity.grid_pos)
	register_entity(test_entity)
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

move_entity_direction :: proc(entity: ^Entity, direction: MoveDirection) {
	entity.moving = true

	delta: [2]int

	switch direction {
	case .Up:
		delta = [2]int { 0, -1 }
	case .Down:
		delta = [2]int { 0, 1 }
	case .Left:
		delta = [2]int { -1, 0 }
	case .Right:
		delta = [2]int { 1, 0 }
	}

	target_pos := entity.grid_pos + delta
	target_entity_id, ok := a.grid_occupancy[target_pos]

	if ok { 
		target_entity := a.entities_by_id[target_entity_id]	
		target_entity.moving = true
		target_entity.grid_pos += delta

		a.grid_occupancy[target_entity.grid_pos] = target_entity_id
	}

	delete_key(&a.grid_occupancy, entity.grid_pos)

	entity.grid_pos = target_pos
	a.grid_occupancy[target_pos] = entity.id
}

update :: proc() {
	if rl.IsKeyDown(.ESCAPE) do a.run = false

	// todo: does not currently support diagonals
	if !a.player.moving {
		if rl.IsKeyDown(.W) {
			move_entity_direction(a.player, MoveDirection.Up)
		} else if rl.IsKeyDown(.S) {
			move_entity_direction(a.player, MoveDirection.Down)
		} else if rl.IsKeyDown(.A) {
			move_entity_direction(a.player, MoveDirection.Left)
		} else if rl.IsKeyDown(.D) {
			move_entity_direction(a.player, MoveDirection.Right)
		}
	}

	// this will probably break
	move_speed: f32 = MOVE_SPEED * 2.0 if rl.IsKeyDown(.LEFT_SHIFT) else MOVE_SPEED
	t: f32 = 1.0 - linalg.exp(-move_speed * f32(a.delta_time))

	for i := 0; i <= a.entities_count - 1; i += 1 {
		entity := &a.entities[i]

		if entity.moving {
			// lerp between current and target positions
			target_grid_pos := grid_to_world(entity.grid_pos)

			pos_diff := target_grid_pos - entity.world_pos
			diff_length := math.sqrt(math.pow(pos_diff.x, 2.0) + math.pow(pos_diff.y, 2.0))

			// set the visual position to the target position when it's close enough
			if diff_length <= .1 {
				entity.moving = false
				entity.world_pos = target_grid_pos
			} else {
				entity.world_pos = entity.world_pos + pos_diff * t
			}
		}
	}

	// since we're using sprite sheets, in a regular DrawTexturePro call with the texture,
	// the shader would receive the entire sprite sheet texture. so instead we draw the texture 
	// as it would be rendered within the frame rectangle, then apply the shader to that texture
	rl.BeginTextureMode(a.player.render_tex)
	rl.ClearBackground(rl.BLANK)

	source	:= a.player.frame_rec
	dest	:= rl.Rectangle { .0, .0, a.player.frame_rec.width, a.player.frame_rec.height }

	rl.DrawTexturePro(a.player.texture^, source, dest, rl.Vector2 {}, .0, rl.WHITE)
	rl.EndTextureMode()
}

draw :: proc() {
	rl.BeginDrawing()
	rl.ClearBackground(BACKGROUND)

	rl.BeginMode2D(a.camera)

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

	// shader_outline := a.shaders[0]
	// rl.BeginShaderMode(shader_outline)

	for i := 0; i <= a.entities_count - 1; i += 1 {
		entity := &a.entities[i]
		dest_rec := rl.Rectangle {
			x = entity.world_pos.x,
			y = entity.world_pos.y,
			width = entity.width,
			height = entity.height
		}

		source_flipped := rl.Rectangle { .0, .0, entity.frame_rec.width, -entity.frame_rec.height }
		rl.DrawTexturePro(
			entity.render_tex.texture,
			source_flipped,
			dest_rec,
			entity.origin,
			.0,
			rl.WHITE
		)

		rl.DrawCircle(i32(dest_rec.x), i32(dest_rec.y), 3.0, rl.RED)
	}			

	// rl.EndShaderMode()

	if a.delta_time != 0 {
		rl.DrawText(rl.TextFormat("%i", int(1.0 / a.delta_time)), 10, 10, 20, rl.WHITE)
	}

	rl.DrawText(rl.TextFormat("grid: %i", a.player.grid_pos), 10, 30, 20, rl.WHITE)
	rl.DrawText(rl.TextFormat("world pos: %f", a.player.world_pos), 10, 50, 20, rl.WHITE)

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
