-- Tank hareketi (ileri/geri + yerinde dönüş, duvar çarpışması). İstemci kendi tankını bununla yürütür;
-- botlar da (adım 3) aynı fonksiyonu sunucuda kullanacak. Sadece sayılarla çalışır.
local TankMove = {}

-- Açıyı (-pi, pi] aralığına getirir
function TankMove.wrapAngle(angle: number): number
	angle = (angle + math.pi) % (2 * math.pi) - math.pi
	if angle <= -math.pi then
		angle += 2 * math.pi
	end
	return angle
end

-- throttle: -1 (geri) .. 1 (ileri), turn: -1 (sağ) .. 1 (sol)
function TankMove.step(x: number, z: number, heading: number, throttle: number, turn: number, dt: number, grid, ringsClosed: number, tank): (number, number, number)
	throttle = math.clamp(throttle, -1, 1)
	turn = math.clamp(turn, -1, 1)
	heading = TankMove.wrapAngle(heading + turn * tank.TurnSpeed * dt)
	local speed = if throttle >= 0 then tank.Speed * throttle else tank.Speed * tank.ReverseFactor * throttle
	local distance = speed * dt
	-- duvardan geçmemek için en çok 1 stud'luk adımlar
	local steps = math.max(1, math.ceil(math.abs(distance)))
	local forwardX, forwardZ = -math.sin(heading), -math.cos(heading)
	for _ = 1, steps do
		x += forwardX * distance / steps
		z += forwardZ * distance / steps
		x, z = grid:collideCircle(x, z, tank.CollideRadius, ringsClosed)
	end
	return x, z, heading
end

return TankMove
