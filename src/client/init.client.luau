-- İstemci giriş noktası: ekran akışını (menü, arama, maç, maç sonu) başlatır. Açılış hatası olursa Output'a uyarı olarak yazılır.
local App = require(script.App)

local ok, err = pcall(App.start)
if not ok then
	warn("[Client] start failed: " .. tostring(err))
end
