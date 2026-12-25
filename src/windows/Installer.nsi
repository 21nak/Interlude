Unicode true
RequestExecutionLevel user
SetCompressor /SOLID lzma
!include "MUI2.nsh"
!include "x64.nsh"
!include "WinVer.nsh"
!include "FileFunc.nsh"
Var Upgrade
Var Stage
Var Backup
!define UNINSTALL_KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\Interlude"
Name "间奏 · Interlude ${VERSION}"
OutFile "dist\Interlude-${VERSION}-Windows-x64.exe"
InstallDir "$LOCALAPPDATA\Programs\Interlude"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "Interlude"
VIAddVersionKey "FileDescription" "间奏 · Interlude 安装程序"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "LegalCopyright" "IdleGoethe"
!define MUI_ICON "src\assets\Interlude.ico"
!define MUI_UNICON "src\assets\Interlude.ico"
!insertmacro MUI_PAGE_WELCOME
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_RUN "$INSTDIR\Interlude.exe"
!define MUI_FINISHPAGE_RUN_TEXT "打开间奏，点击任务栏右下角的心电波图标"
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "SimpChinese"

!macro CheckInstalledFile
  checkFile:
  ${If} ${FileExists} "$INSTDIR\Interlude.exe"
    ClearErrors
    FileOpen $0 "$INSTDIR\Interlude.exe" a
    ${If} ${Errors}
      MessageBox MB_RETRYCANCEL|MB_ICONEXCLAMATION "无法写入 $INSTDIR\Interlude.exe。$\r$\n$\r$\n如果间奏正在运行，请右键点击任务栏右下角的间奏图标，选择「退出间奏」后点「重试」。如果已经退出，请检查文件是否被占用或只读。" /SD IDCANCEL IDRETRY checkFile
      SetErrorLevel 32
      Abort
    ${EndIf}
    FileClose $0
  ${EndIf}
!macroend

Function .onInit
  ${IfNot} ${RunningX64}
  ${OrIfNot} ${AtLeastWin10}
    MessageBox MB_OK|MB_ICONSTOP "需要 Windows 10 或 Windows 11（64 位）。" /SD IDOK
    Abort
  ${EndIf}
  SetRegView 64
  ${GetParameters} $0
  ${If} $0 == "/S /UPDATE"
    StrCpy $Upgrade 1
    StrCpy $INSTDIR "$LOCALAPPDATA\Programs\Interlude"
    StrCpy $1 120
    waitForExit:
    ClearErrors
    FileOpen $2 "$INSTDIR\Interlude.exe" a
    ${If} ${Errors}
      Sleep 250
      IntOp $1 $1 - 1
      IntCmp $1 0 timeout timeout waitForExit
      timeout:
      SetErrorLevel 32
      Abort
    ${EndIf}
    FileClose $2
  ${EndIf}
  ReadRegDWORD $0 HKLM "SOFTWARE\Microsoft\NET Framework Setup\NDP\v4\Full" "Release"
  ${If} $0 < 528040
    MessageBox MB_OK|MB_ICONSTOP "请先安装 Microsoft .NET Framework 4.8 或更高版本。" /SD IDOK
    Abort
  ${EndIf}
FunctionEnd

Function un.onInit
  SetRegView 64
FunctionEnd

!macro RemoveProgramFiles
  Delete "$INSTDIR\Interlude.exe"
  Delete "$INSTDIR\Interlude.ico"
  Delete "$INSTDIR\WebView2Loader.dll"
  Delete "$INSTDIR\Microsoft.Web.WebView2.Core.dll"
  Delete "$INSTDIR\Microsoft.Web.WebView2.WinForms.dll"
  Delete "$INSTDIR\LICENSE"
  Delete "$INSTDIR\WebView2-LICENSE.txt"
  Delete "$INSTDIR\WebView2-NOTICE.txt"
  Delete "$INSTDIR\web\index.html"
  Delete "$INSTDIR\web\app.js"
  Delete "$INSTDIR\web\backdrop.html"
  Delete "$INSTDIR\web\scenery\morning-??.webp"
  Delete "$INSTDIR\web\scenery\afternoon-??.webp"
  Delete "$INSTDIR\web\scenery\evening-??.webp"
  Delete "$INSTDIR\web\scenery\night-??.webp"
  Delete "$INSTDIR\web\scenery\CREDITS.txt"
  Delete "$INSTDIR\web\scenery\meta.js"
  RMDir "$INSTDIR\web\scenery"
  RMDir "$INSTDIR\web"
  Delete "$INSTDIR\Uninstall.exe"
  RMDir "$INSTDIR"
!macroend

Section "Interlude"
  !insertmacro CheckInstalledFile
  StrCpy $Stage "$INSTDIR"
  ${If} $Upgrade == 1
    GetTempFileName $Stage "$LOCALAPPDATA\Programs"
    IfErrors upgradeFailed
    Delete "$Stage"
    StrCpy $Backup "$Stage.previous"
  ${EndIf}
  SetOutPath "$Stage"
  ClearErrors
  File /r ".build\windows\app\*"
  WriteUninstaller "$Stage\Uninstall.exe"
  ${If} $Upgrade == 1
    IfErrors upgradeFailed
    SetOutPath "$LOCALAPPDATA\Programs"
    ClearErrors
    Rename "$INSTDIR" "$Backup"
    IfErrors upgradeFailed
    Rename "$Stage" "$INSTDIR"
    ${If} ${Errors}
      Rename "$Backup" "$INSTDIR"
      Goto upgradeFailed
    ${EndIf}
    ClearErrors
    Exec '"$INSTDIR\Interlude.exe" --background'
    ${If} ${Errors}
      Rename "$INSTDIR" "$Stage"
      Rename "$Backup" "$INSTDIR"
      Goto upgradeFailed
    ${EndIf}
    Push $INSTDIR
    StrCpy $INSTDIR "$Backup"
    !insertmacro RemoveProgramFiles
    Pop $INSTDIR
  ${EndIf}
  CreateShortcut "$SMPROGRAMS\间奏 · Interlude.lnk" "$INSTDIR\Interlude.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayName" "间奏 · Interlude"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "Publisher" "IdleGoethe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "DisplayIcon" "$INSTDIR\Interlude.exe"
  WriteRegStr HKCU "${UNINSTALL_KEY}" "UninstallString" '$\"$INSTDIR\Uninstall.exe$\"'
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${UNINSTALL_KEY}" "NoRepair" 1
  Goto done
  upgradeFailed:
  Exec '"$INSTDIR\Interlude.exe" --background'
  SetErrorLevel 1
  Abort
  done:
SectionEnd

Section "Uninstall"
  !insertmacro CheckInstalledFile
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Interlude"
  DeleteRegKey HKCU "${UNINSTALL_KEY}"
  Delete "$SMPROGRAMS\间奏 · Interlude.lnk"
  !insertmacro RemoveProgramFiles
SectionEnd
