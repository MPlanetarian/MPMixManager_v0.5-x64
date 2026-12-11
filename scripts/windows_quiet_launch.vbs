' Launch an MP app without a console window of its own.
'
' The .bat launchers are console programs. Double-clicking one, or starting
' it from the tray, opens a black terminal that sits on screen until the real
' window is ready. wscript.exe is a windowed program, so this script can run
' that work hidden. The only window that appears is the app.
'
' Usage:
'   wscript //nologo windows_quiet_launch.vbs <gui|player|manager|mixer|visualizer> [args]

Option Explicit

Dim shell, fso, scriptDir, root, role, extra, i, bat, ps, cmd, full, cascadeSet, cascadeIdx, cascadePos, cascadeOk

Set shell = CreateObject("Wscript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
root = fso.GetParentFolderName(scriptDir)

If WScript.Arguments.Count < 1 Then
    WScript.Quit 1
End If

role = LCase(WScript.Arguments(0))
extra = ""
For i = 1 To WScript.Arguments.Count - 1
    extra = extra & " " & Quote(WScript.Arguments(i))
Next

shell.CurrentDirectory = root
shell.Environment("PROCESS")("MP_QUIET_LAUNCH") = "1"
shell.Environment("PROCESS")("MP_APP_USER_MODEL_ID") = AppIdFor(role)

' The tray counts open visualizer windows and stores the next slot here.
' Put it on the cmd line itself. Inheriting it through wscript is not enough:
' the bat starts pythonw with `start`, and a missed variable puts every
' window on the same rectangle, which looks like a second click did nothing.
cascadeSet = ""
If role = "visualizer" Then
    cascadeIdx = shell.Environment("PROCESS")("MP_VISUALIZER_CASCADE_INDEX")
    cascadeOk = True
    If cascadeIdx = "" Then
        cascadeOk = False
    Else
        For cascadePos = 1 To Len(cascadeIdx)
            If Mid(cascadeIdx, cascadePos, 1) < "0" Or Mid(cascadeIdx, cascadePos, 1) > "9" Then
                cascadeOk = False
            End If
        Next
    End If
    If cascadeOk Then
        cascadeSet = " set MP_VISUALIZER_CASCADE_INDEX=" & cascadeIdx & "&&"
    End If
End If

If role = "manager" Then
    ps = shell.ExpandEnvironmentStrings("%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe")
    ' Style 0 is hidden. manager.ps1 then opens Windows Terminal, or one
    ' console when Terminal is not installed. That is the single window.
    ' The tray sets this so that window opens fullscreen. A desktop shortcut
    ' does not, and the manager stays at its normal size.
    full = ""
    If shell.Environment("PROCESS")("MP_TRAY_MANAGER_FULLSCREEN") = "1" Then
        full = " set MP_TRAY_MANAGER_FULLSCREEN=1&&"
    End If
    ' The tray clears MP_TRAY_MANAGER_FULLSCREEN as soon as this hand-off
    ' returns, so an environment-only flag races the child. Pass it on the
    ' command line too: manager.ps1 reads -FullScreen directly, and the
    ' environment form stays for an older manager.ps1. Do not append a second
    ' -FullScreen when the tray already put one in `extra`: PowerShell rejects
    ' a switch bound twice and the manager never starts.
    If shell.Environment("PROCESS")("MP_TRAY_MANAGER_FULLSCREEN") = "1" And InStr(LCase(extra), "-fullscreen") = 0 Then
        extra = extra & " -FullScreen"
    End If
    cmd = "cmd.exe /c set MP_QUIET_LAUNCH=1&& set MP_APP_USER_MODEL_ID=" & AppIdFor(role) & "&&" & full & " " & Quote(ps) & " -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Quote(root & "\manager.ps1") & extra
    shell.Run cmd, 0, False
    WScript.Quit 0
End If

Select Case role
    Case "gui"
        bat = root & "\launch_mp_gui.bat"
    Case "player", "liquid"
        bat = root & "\launch_liquid_glass.bat"
    Case "mixer"
        bat = root & "\launch_liquid_mixer.bat"
    Case "visualizer"
        bat = root & "\launch_liquid_visualizer.bat"
    Case Else
        WScript.Quit 1
End Select

If Not fso.FileExists(bat) Then
    WScript.Quit 1
End If

' Style 0 is hidden. The bat finds Python and starts pythonw, then exits.
cmd = "cmd.exe /c set MP_QUIET_LAUNCH=1&& set MP_APP_USER_MODEL_ID=" & AppIdFor(role) & "&&" & cascadeSet & " call " & Quote(bat) & extra
shell.Run cmd, 0, False

Function AppIdFor(roleName)
    Select Case LCase(roleName)
        Case "gui"
            AppIdFor = "MPlanetarian.MPMixManager.Gui"
        Case "player", "liquid"
            AppIdFor = "MPlanetarian.MPMixManager.LiquidPlayer"
        Case "visualizer"
            AppIdFor = "MPlanetarian.MPMixManager.Visualizer"
        Case "mixer"
            AppIdFor = "MPlanetarian.MPMixManager.Mixer"
        Case "manager"
            AppIdFor = "MPlanetarian.MPMixManager.Manager"
        Case Else
            AppIdFor = "MPlanetarian.MPMixManager.LiquidPlayer"
    End Select
End Function

Function Quote(value)
    Quote = """" & Replace(value, """", """""") & """"
End Function
