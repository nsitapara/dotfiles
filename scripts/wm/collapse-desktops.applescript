-- Remove every macOS desktop but the first on each display.
-- Mission Control moves a removed desktop's windows onto the display's
-- remaining desktop, so nothing closes. Since macOS 27 its controls live in
-- the WindowManager process: each display is an "mc.display" group whose
-- "mc.spaces.list" holds one "Exit To Desktop N" thumbnail per desktop.

on ident(e)
	tell application "System Events"
		try
			return value of attribute "AXIdentifier" of e
		on error
			return ""
		end try
	end tell
end ident

on thumbnailLists()
	set found to {}
	tell application "System Events"
		repeat with g in (UI elements of process "WindowManager")
			if my ident(g) is "mc.display" then
				repeat with s in (UI elements of g)
					if my ident(s) is "mc.spaces" then
						repeat with l in (UI elements of s)
							if my ident(l) is "mc.spaces.list" then set end of found to l
						end repeat
					end if
				end repeat
			end if
		end repeat
	end tell
	return found
end thumbnailLists

on run
	set opened to false
	if (count of my thumbnailLists()) is 0 then
		do shell script "open -a 'Mission Control'"
		set opened to true
		repeat 30 times
			if (count of my thumbnailLists()) > 0 then exit repeat
			delay 0.1
		end repeat
	end if
	set removed to 0
	try
		if (count of my thumbnailLists()) is 0 then error "Mission Control did not expose its desktops."
		-- Last first, and read Mission Control again after every removal.
		repeat 24 times
			set didRemove to false
			repeat with l in my thumbnailLists()
				tell application "System Events"
					set thumbs to UI elements of l
					if (count of thumbs) > 1 then
						perform action "AXRemoveDesktop" of (last item of thumbs)
						set didRemove to true
					end if
				end tell
				if didRemove then exit repeat
			end repeat
			if not didRemove then exit repeat
			set removed to removed + 1
			delay 0.6
		end repeat
	on error message
		if opened then do shell script "open -a 'Mission Control'"
		error message
	end try
	-- Opening Mission Control a second time closes it.
	if opened then do shell script "open -a 'Mission Control'"
	return "Removed " & removed & " extra desktops."
end run
