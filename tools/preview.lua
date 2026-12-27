-- Draws the window's two views as an HTML page from the fake frames' anchors, to catch overlap
-- and overflow offline: PREVIEW=out.html TOOL=smoke tools/plan.sh. Fonts, map art and icons are
-- stand-ins, so it shows layout and colour only.
return function(FakeUI, ns, panel, path)
    local State = FakeUI.State
    local SIZE = { Fancy24Font = 24, Fancy18Font = 18, GameFontHighlightSmall = 10, GameFontNormalSmall = 10 }
    local function fontSize(s) return SIZE[s.font] or 12 end
    local rect
    local function natural(f)
        local s = State(f)
        if s.widgetType ~= "FontString" then return s.width or 0, s.height or 0 end
        local size = fontSize(s)
        local width = s.width or #(s.text or "") * size * 0.52
        return width, s.width and size > 14 and size * 1.2 or f:GetStringHeight()
    end
    local function anchor(r, point)
        local x = point:find("LEFT") and r.l or point:find("RIGHT") and r.r or (r.l + r.r) / 2
        local y = point:find("TOP") and r.t or point:find("BOTTOM") and r.b or (r.t + r.b) / 2
        return x, y
    end
    function rect(f)
        if f == panel.frame then return { l = 0, t = 0, r = State(f).width, b = State(f).height } end
        local s = State(f)
        local parent = s.parent
        if #s.points == 0 then return rect(parent) end   -- a scroll child
        local l, r, t, b
        local w, h = natural(f)
        local cx, cy
        for _, p in ipairs(s.points) do
            local point, a2, a3, a4, a5 = p[1], p[2], p[3], p[4], p[5]
            if point == "ALL" then return rect(a2 or parent) end
            local target, relative, x, y = parent, point, 0, 0
            if type(a2) == "number" then x, y = a2, a3 or 0
            elseif a2 then target, relative, x, y = a2, a3 or point, a4 or 0, a5 or 0 end
            local ax, ay = anchor(rect(target), relative)
            ax, ay = ax + x, ay - y
            if point:find("LEFT") then l = ax elseif point:find("RIGHT") then r = ax else cx = ax end
            if point:find("TOP") then t = ay elseif point:find("BOTTOM") then b = ay else cy = ay end
        end
        if not l and not r then l = cx - w / 2 end
        if not t and not b then t = cy - h / 2 end
        l, t = l or r - w, t or b - h
        return { l = l, t = t, r = r or l + w, b = b or t + h }
    end
    local out = {}
    local function css(c, a) return ("rgba(%d,%d,%d,%.2f)"):format(c[1] * 255, c[2] * 255, c[3] * 255, a or c[4] or 1) end
    local ORDER = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4 }
    local function draw(f, ox, oy)
        local s = State(f)
        if not s.shown then return end
        local q = rect(f)
        local style = ("left:%.1fpx;top:%.1fpx;width:%.1fpx;height:%.1fpx;"):format(q.l - ox, q.t - oy, q.r - q.l, q.b - q.t)
        if s.widgetType == "FontString" then
            style = style .. ("font-size:%dpx;color:%s;"):format(fontSize(s), css(s.color or { 1, 1, 1 }))
            local text = (s.text or ""):gsub("&", "&amp;"):gsub("<", "&lt;"):gsub("\n", "<br>")
            out[#out + 1] = ("<div style='%s%s'>%s</div>"):format(style, s.width and "" or "white-space:nowrap;", text)
        elseif s.widgetType == "Texture" then
            if s.gradient then style = style .. ("background:linear-gradient(to top,%s,%s);"):format(css(s.gradient[1]), css(s.gradient[2]))
            elseif s.color then style = style .. "background:" .. css(s.color) .. ";"
            elseif s.atlas then style = style .. "background:#c9974a;border-radius:30%;"
            else style = style .. "background:#4d6b45;outline:1px dotted #789;" end
            out[#out + 1] = "<div style='" .. style .. "'></div>"
        else
            local clip = s.clips or s.widgetType == "ScrollFrame"
            out[#out + 1] = "<div style='" .. style .. (clip and "overflow:hidden;" or "") .. "'>"
            local order = {}
            for i, child in ipairs(s.children) do
                local cs = State(child)
                local rank = cs.widgetType == "Texture" and (ORDER[cs.layer] or 3) or cs.widgetType == "FontString" and 4 or 5
                order[i] = { child, rank * 1000 + i }
            end
            table.sort(order, function(a, b) return a[2] < b[2] end)
            for _, o in ipairs(order) do draw(o[1], q.l, q.t) end
            out[#out + 1] = "</div>"
        end
    end
    local was = State(panel.views.settings).shown and "settings" or "journey"
    for _, view in ipairs({ "journey", "settings" }) do
        ns.Panel.SetView(view)
        out[#out + 1] = "<div style='position:relative;width:480px;height:600px;display:inline-block;margin:10px'>"
        draw(panel.frame, 0, 0)
        out[#out + 1] = "</div>"
    end
    ns.Panel.SetView(was)
    local file = assert(io.open(path, "w"))
    file:write("<!DOCTYPE html><style>body{background:#345;font-family:sans-serif}div div{position:absolute}</style>", table.concat(out))
    file:close()
end
