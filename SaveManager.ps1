#Requires -Version 5.1
# GTA VI - Save Manager / Gestor de partidas (Vice City Sunset)
# Bilingual ES / EN · Unified campaign across VODKA & LARP · F2 In-Game HUD Overlay

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

# --- Win32 nativo para HUD Overlay (F2) + Overlay Smartphone Interactivo (F3) ---
if (-not ('SaveMgrOverlayNative' -as [type])) {
    Add-Type -ReferencedAssemblies 'System.Windows.Forms' -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Windows.Forms;

public static class SaveMgrOverlayNative {
    public const int GWL_EXSTYLE       = -20;
    public const int WS_EX_TRANSPARENT = 0x00000020;
    public const int WS_EX_TOOLWINDOW  = 0x00000080;
    public const int WS_EX_NOACTIVATE  = 0x08000000;
    public const uint SWP_NOSIZE       = 0x0001;
    public const uint SWP_NOMOVE       = 0x0002;
    public const uint SWP_NOACTIVATE   = 0x0010;
    public const int WM_HOTKEY         = 0x0312;
    public const uint VK_F2            = 0x71;
    public const uint VK_F3            = 0x72;
    public static readonly IntPtr HWND_TOPMOST = new IntPtr(-1);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern int GetWindowLong(IntPtr hWnd, int nIndex);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern int SetWindowLong(IntPtr hWnd, int nIndex, int dwNewLong);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool RegisterHotKey(IntPtr hWnd, int id, uint fsModifiers, uint vk);

    [DllImport("user32.dll", SetLastError = true)]
    public static extern bool UnregisterHotKey(IntPtr hWnd, int id);

    [DllImport("user32.dll")]
    public static extern short GetAsyncKeyState(int vKey);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT { public int Left; public int Top; public int Right; public int Bottom; }

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

    // XInput nativo para control de Xbox (soporta xinput1_4.dll con fallback a xinput9_1_0.dll)
    [StructLayout(LayoutKind.Sequential)]
    public struct XINPUT_GAMEPAD {
        public ushort wButtons;
        public byte bLeftTrigger;
        public byte bRightTrigger;
        public short sThumbLX;
        public short sThumbLY;
        public short sThumbRX;
        public short sThumbRY;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct XINPUT_STATE {
        public uint dwPacketNumber;
        public XINPUT_GAMEPAD Gamepad;
    }

    [DllImport("xinput1_4.dll", EntryPoint = "XInputGetState")]
    private static extern uint XInputGetState14(uint dwUserIndex, out XINPUT_STATE pState);

    [DllImport("xinput9_1_0.dll", EntryPoint = "XInputGetState")]
    private static extern uint XInputGetState910(uint dwUserIndex, out XINPUT_STATE pState);

    private static bool _useFallbackXInput = false;

    public static ushort GetActiveGamepadButtons() {
        for (uint i = 0; i < 4; i++) {
            XINPUT_STATE st;
            uint res;
            try {
                res = _useFallbackXInput ? XInputGetState910(i, out st) : XInputGetState14(i, out st);
            } catch (DllNotFoundException) {
                _useFallbackXInput = true;
                try { res = XInputGetState910(i, out st); } catch { return 0; }
            } catch {
                return 0;
            }
            if (res == 0) {
                return st.Gamepad.wButtons;
            }
        }
        return 0;
    }

    public static void MakeOverlayClickThrough(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return;
        int ex = GetWindowLong(hwnd, GWL_EXSTYLE);
        SetWindowLong(hwnd, GWL_EXSTYLE, ex | WS_EX_TRANSPARENT | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE);
    }

    public static void MakeToolWindowInteractive(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return;
        int ex = GetWindowLong(hwnd, GWL_EXSTYLE);
        SetWindowLong(hwnd, GWL_EXSTYLE, ex | WS_EX_TOOLWINDOW);
    }

    public static void AssertTopMostNoActivate(IntPtr hwnd) {
        if (hwnd == IntPtr.Zero) return;
        SetWindowPos(hwnd, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
    }
}

public class SaveMgrF2HotkeyListener : NativeWindow, IDisposable {
    public event EventHandler HotkeyPressed;
    public bool IsF2Registered { get; private set; }
    private int _idF2;

    public SaveMgrF2HotkeyListener(int idF2) {
        _idF2 = idF2;
        this.CreateHandle(new CreateParams());
        IsF2Registered = SaveMgrOverlayNative.RegisterHotKey(this.Handle, _idF2, 0, SaveMgrOverlayNative.VK_F2);
    }

    protected override void WndProc(ref Message m) {
        if (m.Msg == SaveMgrOverlayNative.WM_HOTKEY && m.WParam.ToInt32() == _idF2) {
            var handler = HotkeyPressed;
            if (handler != null) handler(this, EventArgs.Empty);
        }
        base.WndProc(ref m);
    }

    public void Dispose() {
        if (this.Handle != IntPtr.Zero) {
            if (IsF2Registered) { SaveMgrOverlayNative.UnregisterHotKey(this.Handle, _idF2); IsF2Registered = false; }
            this.DestroyHandle();
        }
    }
}
'@
}

$ErrorActionPreference = 'Stop'
$script:AppVersion = 'v1.0.3'

# --- Rutas base ---
$AppRoot      = Split-Path -Parent $MyInvocation.MyCommand.Path
$DbRoot       = Join-Path $AppRoot 'saves-db'
$SafetyRoot   = Join-Path $AppRoot 'seguridad'
$ReplacedRoot = Join-Path $SafetyRoot 'reemplazados'
$AssetsRoot   = Join-Path $AppRoot 'assets'
$BannerPath   = Join-Path $AssetsRoot 'vice-banner.jpg'
$IconPath     = Join-Path $AssetsRoot 'vice-icon.ico'
$GuidePath    = Join-Path $AppRoot 'Guia-Save-Manager.html'
$ConfigPath   = Join-Path $AppRoot 'config.json'
New-Item -ItemType Directory -Force $DbRoot, $SafetyRoot, $ReplacedRoot, $AssetsRoot | Out-Null

# --- Diccionario bilingüe ES / EN (tono amable y natural) ---
$script:Strings = @{
    es = @{
        AppWindowTitle     = 'GTA VI · Gestor de partidas'
        HeaderTitle        = 'GESTOR DE PARTIDAS'
        HeaderSubtitle     = 'GTA VI  ·  VODKA v0.7.7 / LARP v0.6.3'
        WatchLive          = '● Vigilando'
        WatchPaused        = '○ En pausa'
        BtnPause           = 'Pausar'
        BtnResume          = 'Reanudar'
        BtnAddPortTip      = 'Agregar otra carpeta de VODKA o LARP'
        BtnHelpTip         = 'Abrir guía interactiva de uso (ES / EN)'
        FooterGuideOpened  = 'Abriendo guía de uso en tu navegador...'
        MsgGuideMissing    = 'No se encontró el archivo Guia-Save-Manager.html en la carpeta del Gestor.'
        BadgePrincipalFmt  = 'PARTIDA ACTUAL · #{0:D3}'
        BadgeNew           = 'PARTIDA ACTUAL · NUEVA'
        GameRunningFmt     = '● {0} abierto'
        GameClosed         = '● Listo para jugar'
        GameNeedsSyncFmt   = '● Se copiará {0} a {1} al abrir'
        BtnPlay            = '▶   Jugar ahora'
        BtnSyncPlay        = '▶   Sincronizar y jugar'
        BtnPlaying         = '●  Jugando...'
        BtnCapture         = 'Guardar copia'
        BtnStartFresh      = 'Partida nueva'
        BtnHud             = 'Overlay (F2)'
        BtnHudOn           = 'Overlay (F2) ●'
        BtnHudTip          = 'Mostrar u ocultar HUD y Smartphone dentro del juego (F2 o LB + ↓)'
        CornerTip          = 'Esquina donde aparece el HUD'
        CornerTopRight     = 'Sup. Derecha'
        CornerTopLeft      = 'Sup. Izquierda'
        CornerBottomRight  = 'Inf. Derecha'
        CornerBottomLeft   = 'Inf. Izquierda'
        BtnRefresh         = 'Actualizar'
        CampaignTitle      = 'MIS MISIONES'
        CountSingular      = '1 partida'
        CountPluralFmt     = '{0} partidas'
        SearchTip          = 'Buscar por misión o nota'
        ToastCheck         = 'Aviso 5 s'
        ToastCheckTip      = 'Mostrar un aviso corto en pantalla cuando el juego guarde una misión nueva'
        BtnImport          = 'Importar partida'
        ColState           = 'Estado'
        ColNum             = '#'
        ColMission         = 'Misión / Guardado'
        ColType            = 'Tipo'
        ColDate            = 'Fecha'
        ColPort            = 'Port'
        ColNote            = 'Nota'
        StatePrincipal     = '★ Actual'
        StatePrincipalPin  = '★ Actual 📌'
        StatePinned        = '📌 Protegida'
        StateNext          = '⏭ Siguiente'
        StateFuture        = 'Siguiente'
        StatePast          = 'Guardada'
        BtnPin             = '📌 Proteger'
        BtnUnpin           = '📌 Quitar pin'
        BtnPinTip          = 'Protege esta misión para que no se borre ni se sobrescriba automáticamente'
        MsgPinnedNoDelete  = 'Esta partida está protegida (📌). Quítale el pin primero si deseas borrarla.'
        FooterPinnedFmt    = '📌 {0} ({1}) protegida contra cambios y borrado.'
        FooterUnpinnedFmt  = 'Pin quitado de {0} ({1}).'
        PhonePortTip       = 'Cambiar de port (VODKA ↔ LARP) · RB en control o Tab'
        PageEmpty          = 'Aún no hay partidas guardadas'
        PageRangeFmt       = 'Mostrando {0}–{1} de {2}'
        PageInfoFmt        = 'Página {0} / {1}'
        BtnPrev            = '◀  Anterior'
        BtnNext            = 'Siguiente  ▶'
        BtnSetPrincipal    = '★  Usar esta partida'
        BtnSetPrincipalFmt = '★  Usar {0} ({1})'
        BtnRename          = 'Renombrar / Nota'
        BtnOpenFolder      = 'Ver carpeta'
        BtnDelete          = 'Quitar'
        BtnReplaced        = 'Historial viejo'
        BtnOpenDb          = 'Carpeta saves'
        NextReplaceFmt     = 'Al pasar de misión actualizará #{0:D3} ({1}){2}'
        NextReplaceExtra   = ' (las otras {0} siguen a salvo)'
        NextCreateFmt      = 'Al pasar de misión se guardará como #{0:D3}'
        EmptySaveTitle     = 'Sin partida activa'
        ProfileOnlyTitle   = 'Solo perfil (sin guardado aún)'
        IncompleteTitle    = 'Guardado incompleto'
        EmptySaveHint      = 'Carpeta vacía. Dale a Jugar ahora y tu primera misión aparecerá aquí.'
        ProfileOnlyHint    = '{0} archivos de perfil. En cuanto guardes tu primera misión aparecerá aquí.'
        UntitledSave       = 'Guardado sin título'
        SaveTypeManual     = 'Manual'
        SaveTypeManualCap  = 'Copia manual'
        SaveTypeDefault    = 'Guardado'
        FooterReady        = 'Todo listo · Vigilando tus misiones (F2 o LB+↓ para Overlays)'
        FooterReadyCompat  = 'Todo listo · Vigilando tus misiones (F2 o LB+↓ para Overlays)'
        FooterRefreshed    = 'Lista actualizada.'
        FooterPortChanged  = 'Cambiaste a {0}.'
        FooterWatchOn      = 'Vigilancia activada de nuevo.'
        FooterWatchOff     = 'Vigilancia en pausa.'
        FooterHudOn        = 'HUD visible (pulsa F2 cuando quieras ocultarlo).'
        FooterHudOff       = 'HUD oculto (pulsa F2 dentro del juego para verlo).'
        FooterCornerFmt    = 'Posición del HUD cambiada a {0}.'
        FooterDetectingFmt = 'Guardado detectado ({0})... terminando de copiar...'
        FooterLaunchingFmt = 'Abriendo {0} {1}...'
        FooterLoadedFmt    = 'Listo · {0} ({1}) ya está cargada.'
        FooterUpdatedFmt   = 'Actualizamos {0} -> {1}.'
        FooterDeletedFmt   = 'Se quitó {0} ({1}) de la lista.'
        FooterFreshDone    = 'Carpeta de {0} lista para empezar desde cero.'
        FooterNoChangeFmt  = 'Sin cambios nuevos en {0}.'
        FooterRetryingFmt  = '{0} Volviendo a intentar...'
        FooterImportedFmt  = 'Se importó {0} ({1}).'
        FooterAlreadyFmt   = 'Esa partida ya estaba en tu lista como {0} ({1}).'
        FooterAddedPortFmt = 'Agregamos {0} a tu lista de ports.'
        FooterLangChanged  = 'Idioma cambiado a Español.'
        MsgCopyError       = 'No se pudo verificar la copia del guardado. Se canceló para proteger tu partida.'
        MsgNoActiveSave    = 'Todavía no hay una partida activa en este port para guardar copia.'
        MsgSelectFirst     = 'Elige primero una misión de la lista.'
        MsgCloseGameFirst  = 'Cierra el juego primero ({0}) para cambiar de partida sin riesgos.'
        MsgAlreadyRunning  = '{0} ya está abierto.'
        MsgAlreadyOpen     = 'El Gestor de Partidas ya está abierto en otra ventana. Ciérrala primero para evitar conflictos con F2 y los respaldos.'
        MsgNoLauncher      = "No encontramos el lanzador del juego en:`n{0}"
        MsgLaunchErr       = "No se pudo abrir el juego:`n{0}"
        MsgSafetyErr       = 'No pudimos guardar el respaldo de seguridad previo, así que no tocamos nada.'
        MsgLoadErr         = 'Hubo un problema al copiar la partida. Tu partida anterior sigue a salvo en la carpeta de seguridad.'
        MsgPromoteTitle    = 'Cambiar partida'
        MsgPromoteLater    = "¿Quieres cargar {0} · {1} en {2}?`n`nTus otras {3} misiones siguientes se quedan guardadas. Cuando avances a una misión nueva, se irán actualizando en orden y guardaremos copia en Historial viejo."
        MsgPromoteEnd      = "¿Quieres cargar {0} · {1} en {2}?`n`nCuando avances a una misión nueva, se agregará como #{3:D3}."
        MsgPlayDiffTitle   = '¿Con cuál misión quieres jugar?'
        MsgPlayDiffBody    = "Tienes marcada {0} · {1}, pero ahora mismo está cargada #{2:D3} · {3}.`n`n¿Quieres cambiar a {1} antes de abrir el juego?`n`nSí = Cambiar y jugar   |   No = Jugar con la actual"
        MsgDblClickTitle   = 'Abrir misión'
        MsgDblClickBody    = "{0} · {1} en {2}`n`n¿Quieres cargarla y abrir el juego de una vez?`n`nSí = Cargar y jugar   |   No = Solo dejarla lista"
        MsgFreshTitle      = 'Empezar desde cero'
        MsgFreshBody       = "Vamos a guardar un respaldo de tu partida actual y dejar limpia la carpeta de {0} para empezar desde el principio.`n`nTus misiones de la lista no se borran. ¿Seguimos?"
        MsgDeleteTitle     = 'Quitar de la lista'
        MsgDeleteBody      = "¿Quitar {0} · {1} de tu lista?`n(Tu partida activa dentro del juego no se toca.)"
        MsgCaptureTitle    = 'Guardar copia manual'
        MsgCaptureLbl1     = 'Nombre de la misión o punto:'
        MsgCaptureLbl2     = 'Nota opcional (ej. Antes del atraco):'
        MsgRenameTitle     = 'Editar nombre y nota'
        MsgRenameLbl1      = 'Nombre de la misión:'
        MsgRenameLbl2      = 'Nota personal:'
        MsgCancel          = 'Cancelar'
        MsgSave            = 'Guardar'
        MsgPortPicker      = 'Selecciona la carpeta principal donde tienes instalado VODKA o LARP'
        MsgPortNotFound    = 'En esa carpeta no encontramos vodka.exe ni bin\larp.exe. Elige la carpeta raíz del port.'
        MsgPortExists      = 'Ese port ya está en tu lista.'
        MsgImportPicker    = 'Selecciona la carpeta "saves" (o un respaldo) que quieras importar'
        MsgImportNoSave    = 'No encontramos ningún guardado de GTA VI dentro de esa carpeta.'
        MsgNoPortSetup     = 'No encontramos ninguna carpeta de VODKA o LARP todavía. Pulsa el botón "+" arriba para elegir dónde lo tienes instalado.'
        SavedSameFmt       = 'Actualizada {0} · {1}'
        SavedReplaceFmt    = 'Actualizada {0} -> {1} (copia anterior guardada en Historial viejo)'
        SavedNewFmt        = 'Nueva misión {0} · {1}'
        ToastUpdated       = 'Actualizada'
        ToastNew           = 'Guardada'
        OvBadgeFmt         = '★ ACTUAL · #{0:D3}'
        OvBadgeNew         = '★ ACTUAL · NUEVA'
        OvWatchOn          = '● EN VIVO'
        OvWatchOff         = '○ PAUSA'
        OvNextReplaceFmt   = 'Siguiente misión -> #{0:D3} ({1})'
        OvNextCreateFmt    = 'Siguiente misión -> #{0:D3}'
        FromNewTag         = '(partida nueva)'
        FromNumFmt         = 'en #{0:D3}'
        InitNote           = 'Captura inicial'
        ImportedNote       = 'Importada'
        PhoneBadgeFmt      = 'ACTUAL · #{0:D3}'
        PhoneBadgeSelFmt   = 'SELECCIONADA · #{0:D3}'
        PhoneBadgeNew      = 'ACTUAL · NUEVA'
        PhoneBtnLoad       = '▶   Cargar misión'
        PhoneHint          = 'F2/B cerrar · ↑↓ elegir · RB port · A cargar'
        PhoneStepClose     = '1/3 · Cerrando el juego...'
        PhoneStepCopyFmt   = '2/3 · Cargando {0}...'
        PhoneStepLaunchFmt = '3/3 · Abriendo {0}...'
        PhoneDone          = '✓ ¡Listo! Entrando a tu misión...'
        PhoneEmpty         = 'Aún no tienes misiones guardadas'
    }
    en = @{
        AppWindowTitle     = 'GTA VI · Save Manager'
        HeaderTitle        = 'SAVE MANAGER'
        HeaderSubtitle     = 'GTA VI  ·  VODKA v0.7.7 / LARP v0.6.3'
        WatchLive          = '● Watching'
        WatchPaused        = '○ Paused'
        BtnPause           = 'Pause'
        BtnResume          = 'Resume'
        BtnAddPortTip      = 'Add a VODKA or LARP folder'
        BtnHelpTip         = 'Open interactive user guide (ES / EN)'
        FooterGuideOpened  = 'Opening user guide in your browser...'
        MsgGuideMissing    = 'Guia-Save-Manager.html was not found in the Save Manager folder.'
        BadgePrincipalFmt  = 'ACTIVE SAVE · #{0:D3}'
        BadgeNew           = 'ACTIVE SAVE · NEW'
        GameRunningFmt     = '● {0} running'
        GameClosed         = '● Ready to play'
        GameNeedsSyncFmt   = '● Will sync {0} to {1} on launch'
        BtnPlay            = '▶   Play now'
        BtnSyncPlay        = '▶   Sync & Play'
        BtnPlaying         = '●  Playing...'
        BtnCapture         = 'Quick backup'
        BtnStartFresh      = 'New game'
        BtnHud             = 'Overlay (F2)'
        BtnHudOn           = 'Overlay (F2) ●'
        BtnHudTip          = 'Toggle in-game HUD and Smartphone overlays (F2 or LB + ↓)'
        CornerTip          = 'HUD screen corner'
        CornerTopRight     = 'Top Right'
        CornerTopLeft      = 'Top Left'
        CornerBottomRight  = 'Bottom Right'
        CornerBottomLeft   = 'Bottom Left'
        BtnRefresh         = 'Refresh'
        CampaignTitle      = 'MY MISSIONS'
        CountSingular      = '1 save'
        CountPluralFmt     = '{0} saves'
        SearchTip          = 'Search by mission or note'
        ToastCheck         = '5s toast'
        ToastCheckTip      = 'Show a brief on-screen notice when the game saves a new mission'
        BtnImport          = 'Import save'
        ColState           = 'Status'
        ColNum             = '#'
        ColMission         = 'Mission / Save'
        ColType            = 'Type'
        ColDate            = 'Date'
        ColPort            = 'Port'
        ColNote            = 'Note'
        StatePrincipal     = '★ Active'
        StatePrincipalPin  = '★ Active 📌'
        StatePinned        = '📌 Locked'
        StateNext          = '⏭ Next'
        StateFuture        = 'Later'
        StatePast          = 'Saved'
        BtnPin             = '📌 Lock'
        BtnUnpin           = '📌 Unlock'
        BtnPinTip          = 'Protect this mission so it cannot be overwritten or deleted by mistake'
        MsgPinnedNoDelete  = 'This save is locked (📌). Unlock it first if you want to remove it.'
        FooterPinnedFmt    = '📌 {0} ({1}) is now protected.'
        FooterUnpinnedFmt  = 'Unlocked {0} ({1}).'
        PhonePortTip       = 'Switch port (VODKA ↔ LARP) · RB on controller or Tab'
        PageEmpty          = 'No saved missions yet'
        PageRangeFmt       = 'Showing {0}–{1} of {2}'
        PageInfoFmt        = 'Page {0} / {1}'
        BtnPrev            = '◀  Prev'
        BtnNext            = 'Next  ▶'
        BtnSetPrincipal    = '★  Use this save'
        BtnSetPrincipalFmt = '★  Use {0} ({1})'
        BtnRename          = 'Rename / Note'
        BtnOpenFolder      = 'Open folder'
        BtnDelete          = 'Remove'
        BtnReplaced        = 'Old backups'
        BtnOpenDb          = 'Saves folder'
        NextReplaceFmt     = 'Next new mission will update #{0:D3} ({1}){2}'
        NextReplaceExtra   = ' ({0} later saves stay untouched)'
        NextCreateFmt      = 'Next new mission will be saved as #{0:D3}'
        EmptySaveTitle     = 'No active save'
        ProfileOnlyTitle   = 'Profile only (no save yet)'
        IncompleteTitle    = 'Incomplete save folder'
        EmptySaveHint      = 'Save folder is empty. Hit Play now and your first mission will appear here.'
        ProfileOnlyHint    = '{0} profile files found. Your first mission will show up as soon as the game saves.'
        UntitledSave       = 'Untitled save'
        SaveTypeManual     = 'Manual'
        SaveTypeManualCap  = 'Manual backup'
        SaveTypeDefault    = 'Save'
        FooterReady        = 'All set · Watching your saves (F2 or LB+↓ for Overlays)'
        FooterReadyCompat  = 'All set · Watching your saves (F2 or LB+↓ for Overlays)'
        FooterRefreshed    = 'List refreshed.'
        FooterPortChanged  = 'Switched to {0}.'
        FooterWatchOn      = 'Live watching resumed.'
        FooterWatchOff     = 'Live watching paused.'
        FooterHudOn        = 'HUD shown (press F2 anytime to hide it).'
        FooterHudOff       = 'HUD hidden (press F2 in-game to show it).'
        FooterCornerFmt    = 'HUD corner set to {0}.'
        FooterDetectingFmt = 'New save detected ({0})... finishing copy...'
        FooterLaunchingFmt = 'Launching {0} {1}...'
        FooterLoadedFmt    = 'Ready · {0} ({1}) is now active.'
        FooterUpdatedFmt   = 'Updated {0} -> {1}.'
        FooterDeletedFmt   = 'Removed {0} ({1}) from the list.'
        FooterFreshDone    = '{0} save folder cleared and ready for a fresh start.'
        FooterNoChangeFmt  = 'No new changes since {0}.'
        FooterRetryingFmt  = '{0} Retrying...'
        FooterImportedFmt  = 'Imported {0} ({1}).'
        FooterAlreadyFmt   = 'That save is already in your list as {0} ({1}).'
        FooterAddedPortFmt = 'Added {0} to your ports list.'
        FooterLangChanged  = 'Language switched to English.'
        MsgCopyError       = 'Could not verify the copied save files. Cancelled to keep your progress safe.'
        MsgNoActiveSave    = 'There is no active save in this port yet.'
        MsgSelectFirst     = 'Pick a mission from the list first.'
        MsgCloseGameFirst  = 'Please close the game ({0}) before switching saves.'
        MsgAlreadyRunning  = '{0} is already running.'
        MsgAlreadyOpen     = 'Save Manager is already running in another window. Close it first to avoid F2 and backup conflicts.'
        MsgNoLauncher      = "Couldn't find the game launcher at:`n{0}"
        MsgLaunchErr       = "Couldn't launch the game:`n{0}"
        MsgSafetyErr       = "Couldn't create a safety backup first, so nothing was changed."
        MsgLoadErr         = 'Something went wrong while copying the save. Your previous save is still safe in the backup folder.'
        MsgPromoteTitle    = 'Switch active save'
        MsgPromoteLater    = "Load {0} · {1} into {2}?`n`nYour {3} later saves stay safe. When you reach a new mission, they'll update in order with copies kept in Old backups."
        MsgPromoteEnd      = "Load {0} · {1} into {2}?`n`nWhen you reach a new mission, it will be saved as #{3:D3}."
        MsgPlayDiffTitle   = 'Which mission do you want to play?'
        MsgPlayDiffBody    = "You selected {0} · {1}, while #{2:D3} · {3} is currently active.`n`nSwitch to {1} before launching?`n`nYes = Switch & Play   |   No = Keep current"
        MsgDblClickTitle   = 'Play mission'
        MsgDblClickBody    = "{0} · {1} on {2}`n`nLoad this mission and launch the game now?`n`nYes = Load & Play   |   No = Just set as active"
        MsgFreshTitle      = 'Start a new game'
        MsgFreshBody       = "We'll back up your current save and clear {0}'s active folder so you can start fresh.`n`nYour mission list stays untouched. Continue?"
        MsgDeleteTitle     = 'Remove from list'
        MsgDeleteBody      = "Remove {0} · {1} from your list?`n(This won't touch your active save inside the game.)"
        MsgCaptureTitle    = 'Save manual backup'
        MsgCaptureLbl1     = 'Mission or checkpoint name:'
        MsgCaptureLbl2     = 'Optional note (e.g. Before the heist):'
        MsgRenameTitle     = 'Edit name & note'
        MsgRenameLbl1      = 'Mission name:'
        MsgRenameLbl2      = 'Personal note:'
        MsgCancel          = 'Cancel'
        MsgSave            = 'Save'
        MsgPortPicker      = 'Choose the main folder where VODKA or LARP is installed'
        MsgPortNotFound    = 'Could not find vodka.exe or bin\larp.exe in that folder. Please select the port root folder.'
        MsgPortExists      = 'That port is already in your list.'
        MsgImportPicker    = 'Choose a "saves" folder (or backup folder) to import'
        MsgImportNoSave    = 'No GTA VI save files were found inside that folder.'
        MsgNoPortSetup     = 'No VODKA or LARP folder detected yet. Click the "+" button at the top to point to your installation.'
        SavedSameFmt       = 'Updated {0} · {1}'
        SavedReplaceFmt    = 'Updated {0} -> {1} (previous copy kept in Old backups)'
        SavedNewFmt        = 'Saved new mission {0} · {1}'
        ToastUpdated       = 'Updated'
        ToastNew           = 'Saved'
        OvBadgeFmt         = '★ ACTIVE · #{0:D3}'
        OvBadgeNew         = '★ ACTIVE · NEW'
        OvWatchOn          = '● LIVE'
        OvWatchOff         = '○ PAUSED'
        OvNextReplaceFmt   = 'Next mission -> #{0:D3} ({1})'
        OvNextCreateFmt    = 'Next mission -> #{0:D3}'
        FromNewTag         = '(new game)'
        FromNumFmt         = 'on #{0:D3}'
        InitNote           = 'Initial backup'
        ImportedNote       = 'Imported'
        PhoneBadgeFmt      = 'ACTIVE · #{0:D3}'
        PhoneBadgeSelFmt   = 'SELECTED · #{0:D3}'
        PhoneBadgeNew      = 'ACTIVE · NEW'
        PhoneBtnLoad       = '▶   Load mission'
        PhoneHint          = 'F2/B close · ↑↓ select · RB port · A load'
        PhoneStepClose     = '1/3 · Closing game...'
        PhoneStepCopyFmt   = '2/3 · Loading {0}...'
        PhoneStepLaunchFmt = '3/3 · Launching {0}...'
        PhoneDone          = '✓ Ready! Entering your mission...'
        PhoneEmpty         = 'No saved missions yet'
    }
}

function T([string]$key) {
    $lang = if ($script:Config -and $script:Config.Language -eq 'en') { 'en' } else { 'es' }
    if ($script:Strings[$lang].ContainsKey($key)) { return $script:Strings[$lang][$key] }
    return $key
}

function TF([string]$key, [object[]]$fmtArgs) {
    return ([string]::Format((T $key), $fmtArgs))
}

# --- Auto-detección de ports VODKA / LARP (compatible con cualquier PC) ---
function Build-PortEntryFromRoot([string]$rootPath, [string]$customName = '') {
    if (-not (Test-Path -LiteralPath $rootPath -PathType Container)) { return $null }
    $cleanRoot = $rootPath.TrimEnd('\')
    $leaf = (Split-Path -Leaf $cleanRoot) -replace '-', ' '
    $saves = Join-Path $cleanRoot 'data\7952987A\saves'

    $vodkaExe = Join-Path $cleanRoot 'vodka.exe'
    $larpExe  = Join-Path $cleanRoot 'bin\larp.exe'
    $larpRootExe = Join-Path $cleanRoot 'larp.exe'

    if (Test-Path -LiteralPath $vodkaExe -PathType Leaf) {
        $launcher = Join-Path $cleanRoot 'Jugar VODKA.cmd'
        if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
            $cand = Join-Path $cleanRoot 'vodka-launcher.exe'
            if (Test-Path -LiteralPath $cand -PathType Leaf) { $launcher = $cand } else { $launcher = $vodkaExe }
        }
        $name = if ($customName) { $customName } else { $leaf }
        $id = 'port-' + ($cleanRoot.ToLowerInvariant() -replace '[^a-z0-9]', '-')
        return [pscustomobject]@{ Id = $id; Name = $name; Root = $cleanRoot; Saves = $saves; Exe = 'vodka'; Launcher = $launcher }
    }
    if ((Test-Path -LiteralPath $larpExe -PathType Leaf) -or (Test-Path -LiteralPath $larpRootExe -PathType Leaf)) {
        $launcher = Join-Path $cleanRoot 'bin\launch.ps1'
        if (-not (Test-Path -LiteralPath $launcher -PathType Leaf)) {
            $cand = Join-Path $cleanRoot 'launcher.cmd'
            if (Test-Path -LiteralPath $cand -PathType Leaf) { $launcher = $cand } else { $launcher = $larpExe }
        }
        $name = if ($customName) { $customName } else { $leaf }
        $id = 'port-' + ($cleanRoot.ToLowerInvariant() -replace '[^a-z0-9]', '-')
        return [pscustomobject]@{ Id = $id; Name = $name; Root = $cleanRoot; Saves = $saves; Exe = 'larp'; Launcher = $launcher }
    }
    return $null
}

# --- Config persistente (1 historial unificado, idioma automático ES/EN y ports custom) ---
function Load-AppConfig {
    $osLang = try { [System.Globalization.CultureInfo]::CurrentUICulture.TwoLetterISOLanguageName.ToLowerInvariant() } catch { 'en' }
    $defaultLang = if ($osLang -eq 'es') { 'es' } else { 'en' }
    $def = [pscustomobject]@{
        Language         = $defaultLang
        SelectedPortId   = ''
        AutoWatch        = $true
        ArchiveMode      = 'per_mission'
        OverlayCorner    = 'TopRight'
        OverlayAutoToast = $true
        GlobalPrincipal  = 0
        CustomPortRoots  = @()
        PhoneLeft        = -1
        PhoneTop         = -1
    }
    if (Test-Path -LiteralPath $ConfigPath) {
        try {
            $c = Get-Content -LiteralPath $ConfigPath -Raw -Encoding UTF8 | ConvertFrom-Json
            if ($c.Language -in @('es', 'en')) { $def.Language = [string]$c.Language }
            if ($c.SelectedPortId) { $def.SelectedPortId = [string]$c.SelectedPortId }
            if ($null -ne $c.AutoWatch) { $def.AutoWatch = [bool]$c.AutoWatch }
            if ($c.OverlayCorner -in @('TopRight', 'TopLeft', 'BottomRight', 'BottomLeft')) { $def.OverlayCorner = [string]$c.OverlayCorner }
            if ($null -ne $c.OverlayAutoToast) { $def.OverlayAutoToast = [bool]$c.OverlayAutoToast }
            if ($c.CustomPortRoots) { $def.CustomPortRoots = @($c.CustomPortRoots | ForEach-Object { [string]$_ }) }
            if ($null -ne $c.PhoneLeft) { $def.PhoneLeft = [double]$c.PhoneLeft }
            if ($null -ne $c.PhoneTop)  { $def.PhoneTop  = [double]$c.PhoneTop }
            if ($null -ne $c.GlobalPrincipal -and [int]$c.GlobalPrincipal -gt 0) {
                $def.GlobalPrincipal = [int]$c.GlobalPrincipal
            } elseif ($c.ActiveNumbers) {
                $best = 0
                foreach ($prop in $c.ActiveNumbers.PSObject.Properties) {
                    if ([int]$prop.Value -gt $best) { $best = [int]$prop.Value }
                }
                $def.GlobalPrincipal = $best
            }
        } catch { }
    }
    $def.ArchiveMode = 'per_mission'
    return $def
}

function Save-AppConfig($cfg) {
    try {
        $cfg.ArchiveMode = 'per_mission'
        $cfg | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $ConfigPath -Encoding UTF8
    } catch { }
}

$script:Config = Load-AppConfig

# Evitar doble instancia simultánea (evita colisiones en F2, saves-db y seguridad)
$script:SingleInstanceCreated = $false
$script:SingleInstanceMutex = New-Object System.Threading.Mutex($true, 'Local\GTA6SaveManager_SingleInstance', [ref]$script:SingleInstanceCreated)
if (-not $script:SingleInstanceCreated) {
    [System.Windows.MessageBox]::Show((T 'MsgAlreadyOpen'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
    exit 0
}

function Discover-AvailablePorts {
    $list = [System.Collections.Generic.List[object]]::new()
    $seenRoots = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)

    foreach ($cr in @($script:Config.CustomPortRoots)) {
        if ([string]::IsNullOrWhiteSpace($cr)) { continue }
        $clean = $cr.TrimEnd('\')
        if ($seenRoots.Contains($clean)) { continue }
        $entry = Build-PortEntryFromRoot $clean
        if ($entry -and $seenRoots.Add($clean)) { $list.Add($entry) }
    }
    # Auto-detección genérica de carpetas VODKA / LARP vecinas en la misma unidad/carpeta padre
    $parentDir = Split-Path -Parent $AppRoot
    if ($parentDir -and (Test-Path -LiteralPath $parentDir -PathType Container)) {
        $siblings = @(Get-ChildItem -LiteralPath $parentDir -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending)
        foreach ($sd in $siblings) {
            if ($seenRoots.Contains($sd.FullName.TrimEnd('\'))) { continue }
            $entry = Build-PortEntryFromRoot $sd.FullName
            if ($entry -and $seenRoots.Add($sd.FullName.TrimEnd('\'))) { $list.Add($entry) }
        }
    }
    return @($list)
}

function Get-ActiveCursor([string]$portId = '') {
    return [int]$script:Config.GlobalPrincipal
}

function Set-ActiveCursor([string]$portId, [int]$num) {
    $script:Config.GlobalPrincipal = $num
    Save-AppConfig $script:Config
}

# --- Utilidades de lectura de Saves GTA VI ---
function Get-SafeFolderName([string]$text, [int]$maxLen = 58) {
    if ([string]::IsNullOrWhiteSpace($text)) { return 'Sin_Nombre' }
    $clean = [regex]::Replace($text.Trim(), '[<>:"/\\|?*\x00-\x1F]', '')
    $clean = [regex]::Replace($clean, '\s+', ' ').Trim(' ', '.')
    if ([string]::IsNullOrWhiteSpace($clean)) { $clean = 'Sin_Nombre' }
    if ($clean.Length -gt $maxLen) { $clean = $clean.Substring(0, $maxLen).Trim(' ', '.') }
    return $clean
}

function Format-DisplayDate([Nullable[DateTime]]$dt) {
    if (-not $dt) { return '-' }
    if ($script:Config.Language -eq 'en') {
        $months = @('Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec')
        return ('{1} {0:dd}, {0:yyyy}, {0:HH:mm}' -f $dt, $months[$dt.Month - 1])
    } else {
        $meses = @('ene','feb','mar','abr','may','jun','jul','ago','sep','oct','nov','dic')
        return ('{0:dd} {1} {0:yyyy}, {0:HH:mm}' -f $dt, $meses[$dt.Month - 1])
    }
}

function Format-DisplayDateString([string]$raw) {
    if ([string]::IsNullOrWhiteSpace($raw) -or $raw -eq '-') { return '-' }
    $parsed = [DateTime]::MinValue
    if ([DateTime]::TryParse($raw, [ref]$parsed)) {
        return (Format-DisplayDate $parsed)
    }
    return $raw
}

# --- Traducción visual al vuelo ES <-> EN para saves (sin modificar el archivo binario del juego) ---
$script:MissionNamePairs = @(
    @('Prólogo',               'Prologue'),
    @('Solo es un rasguño',    'Just a Scratch'),
    @('Entrega de Donnie',     "Donnie's Delivery"),
    @('Historial crediticio',  'Credit History'),
    @('En las nubes',          'In the Clouds'),
    @('Día libre',             'Day Off'),
    @('Cielo despejado',       'Clear Skies'),
    @('Armando una vida',      'Building a Life'),
    @('Vamos de pesca',        'Gone Fishing'),
    @('Atención indeseada',    'Unwanted Attention')
)

function Normalize-LookupKey([string]$text) {
    if ([string]::IsNullOrWhiteSpace($text)) { return '' }
    $n = $text.Trim().ToLowerInvariant().Normalize([System.Text.NormalizationForm]::FormD)
    $sb = New-Object System.Text.StringBuilder
    foreach ($ch in $n.ToCharArray()) {
        if ([System.Globalization.CharUnicodeInfo]::GetUnicodeCategory($ch) -ne [System.Globalization.UnicodeCategory]::NonSpacingMark) {
            [void]$sb.Append($ch)
        }
    }
    return ($sb.ToString() -replace '\s+', ' ')
}

$script:MissionMapEs = @{}
$script:MissionMapEn = @{}
foreach ($pair in $script:MissionNamePairs) {
    $kEs = Normalize-LookupKey $pair[0]
    $kEn = Normalize-LookupKey $pair[1]
    $script:MissionMapEs[$kEs] = $pair[0]; $script:MissionMapEs[$kEn] = $pair[0]
    $script:MissionMapEn[$kEs] = $pair[1]; $script:MissionMapEn[$kEn] = $pair[1]
}

function Format-DisplayMissionName([string]$name) {
    if ([string]::IsNullOrWhiteSpace($name)) { return '' }
    $key = Normalize-LookupKey $name
    $isEn = ($script:Config -and $script:Config.Language -eq 'en')
    if ($isEn) {
        if ($script:MissionMapEn.ContainsKey($key)) { return $script:MissionMapEn[$key] }
    } else {
        if ($script:MissionMapEs.ContainsKey($key)) { return $script:MissionMapEs[$key] }
    }
    return $name
}

function Format-DisplaySaveType([string]$saveType) {
    if ([string]::IsNullOrWhiteSpace($saveType) -or $saveType -eq '-') { return $saveType }
    $key = Normalize-LookupKey $saveType
    $isEn = ($script:Config -and $script:Config.Language -eq 'en')
    switch ($key) {
        'autoguardado'  { return $(if ($isEn) { 'Autosave' } else { 'Autoguardado' }) }
        'autosave'      { return $(if ($isEn) { 'Autosave' } else { 'Autoguardado' }) }
        'copia manual'  { return $(if ($isEn) { 'Manual backup' } else { 'Copia manual' }) }
        'manual backup' { return $(if ($isEn) { 'Manual backup' } else { 'Copia manual' }) }
        'guardado'      { return $(if ($isEn) { 'Save' } else { 'Guardado' }) }
        'save'          { return $(if ($isEn) { 'Save' } else { 'Guardado' }) }
        'manual'        { return 'Manual' }
        default         { return $saveType }
    }
}

function Format-DisplayNote([string]$note) {
    if ([string]::IsNullOrWhiteSpace($note)) { return '' }
    $key = Normalize-LookupKey $note
    $isEn = ($script:Config -and $script:Config.Language -eq 'en')
    switch ($key) {
        'captura inicial'            { return $(if ($isEn) { 'Initial backup' } else { 'Captura inicial' }) }
        'captura inicial automatica' { return $(if ($isEn) { 'Initial backup' } else { 'Captura inicial' }) }
        'initial backup'             { return $(if ($isEn) { 'Initial backup' } else { 'Captura inicial' }) }
        'importado'                  { return $(if ($isEn) { 'Imported' } else { 'Importado' }) }
        'imported'                   { return $(if ($isEn) { 'Imported' } else { 'Importado' }) }
        default                      { return $note }
    }
}

function Parse-SaveHeader([string]$headerPath) {
    $result = [pscustomobject]@{
        RawTitle     = ''
        MissionName  = (T 'UntitledSave')
        SaveType     = (T 'SaveTypeDefault')
        HeaderUnix   = 0
        HeaderDate   = $null
        DataSize     = 0
    }
    if (-not (Test-Path -LiteralPath $headerPath -PathType Leaf)) { return $result }
    try {
        $bytes = [IO.File]::ReadAllBytes($headerPath)
        if ($bytes.Length -ge 40) {
            $result.DataSize = [BitConverter]::ToUInt32($bytes, 4)
            $unix = [BitConverter]::ToUInt32($bytes, 16)
            if ($unix -gt 1500000000 -and $unix -lt 2500000000) {
                $result.HeaderUnix = $unix
                $result.HeaderDate = [DateTimeOffset]::FromUnixTimeSeconds($unix).ToLocalTime().DateTime
            }
            $sliceLen = [Math]::Min($bytes.Length - 36, 260)
            $raw = [Text.Encoding]::Unicode.GetString($bytes, 36, $sliceLen)
            $title = ($raw -split "`0")[0].Trim()
            if ($title) {
                $result.RawTitle = $title
                if ($title -match '^\(([^)]+)\)\s*(.+)$') {
                    $result.SaveType    = $Matches[1].Trim()
                    $result.MissionName = $Matches[2].Trim()
                } else {
                    $result.SaveType    = (T 'SaveTypeManual')
                    $result.MissionName = $title
                }
            }
        }
    } catch { }
    return $result
}

function Inspect-SaveFolder([string]$savesPath) {
    $info = [pscustomobject]@{
        Exists       = $false
        HasSave      = $false
        FileCount    = 0
        Slot         = '-'
        RawTitle     = ''
        MissionName  = (T 'EmptySaveTitle')
        SaveType     = '-'
        LastWrite    = $null
        DataSizeKB   = 0
        Sha256       = ''
        Fingerprint  = ''
        DataFilePath = ''
    }
    if ([string]::IsNullOrWhiteSpace($savesPath) -or -not (Test-Path -LiteralPath $savesPath -PathType Container)) { return $info }
    $info.Exists = $true

    $allFiles = @(Get-ChildItem -LiteralPath $savesPath -Recurse -File -ErrorAction SilentlyContinue)
    $info.FileCount = $allFiles.Count
    if ($allFiles.Count -eq 0) { return $info }

    $sarcDirs = @(Get-ChildItem -LiteralPath $savesPath -Recurse -Directory -Filter 'SARC*' -ErrorAction SilentlyContinue)
    if ($sarcDirs.Count -eq 0) {
        $info.MissionName = (T 'ProfileOnlyTitle')
        return $info
    }

    $candidates = @()
    foreach ($sd in $sarcDirs) {
        $slotName = ($sd.Name -split '~')[0]
        $hdrFile = Get-ChildItem -LiteralPath $sd.FullName -Recurse -File -Filter '1' -ErrorAction SilentlyContinue |
                   Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
        $datFile = $null
        if ($hdrFile) {
            $cand0 = Join-Path $hdrFile.DirectoryName '0'
            if (Test-Path -LiteralPath $cand0 -PathType Leaf) { $datFile = Get-Item -LiteralPath $cand0 }
        }
        if (-not $datFile) {
            $datFile = Get-ChildItem -LiteralPath $sd.FullName -Recurse -File -Filter '0' -ErrorAction SilentlyContinue |
                       Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
        }
        if ($hdrFile -or $datFile) {
            $refTime = if ($datFile) { $datFile.LastWriteTimeUtc } else { $hdrFile.LastWriteTimeUtc }
            $candidates += [pscustomobject]@{
                Slot    = $slotName
                HdrFile = $hdrFile
                DatFile = $datFile
                RefTime = $refTime
            }
        }
    }

    if ($candidates.Count -eq 0) {
        $info.MissionName = (T 'IncompleteTitle')
        return $info
    }

    $latest = $candidates | Sort-Object RefTime -Descending | Select-Object -First 1
    $info.HasSave = $true
    $info.Slot    = $latest.Slot

    if ($latest.HdrFile) {
        $parsed = Parse-SaveHeader $latest.HdrFile.FullName
        $info.RawTitle    = $parsed.RawTitle
        $info.MissionName = $parsed.MissionName
        $info.SaveType    = $parsed.SaveType
        $info.LastWrite   = if ($parsed.HeaderDate) { $parsed.HeaderDate } else { $latest.HdrFile.LastWriteTime }
    }
    if ($latest.DatFile) {
        $info.DataFilePath = $latest.DatFile.FullName
        $info.DataSizeKB   = [math]::Round($latest.DatFile.Length / 1KB, 1)
        if (-not $info.LastWrite) { $info.LastWrite = $latest.DatFile.LastWriteTime }
        try {
            $info.Sha256 = (Get-FileHash -LiteralPath $latest.DatFile.FullName -Algorithm SHA256).Hash
        } catch { }
    }

    $fpParts = foreach ($c in ($candidates | Sort-Object Slot)) {
        $t = if ($c.DatFile) { "$($c.DatFile.Length):$($c.DatFile.LastWriteTimeUtc.Ticks)" } else { '0:0' }
        $h = if ($c.HdrFile) { "$($c.HdrFile.Length):$($c.HdrFile.LastWriteTimeUtc.Ticks)" } else { '0:0' }
        "$($c.Slot)=$t|$h"
    }
    $info.Fingerprint = $fpParts -join ';'
    return $info
}

function Copy-FolderVerified([string]$srcDir, [string]$dstDir) {
    $srcNorm = $srcDir.TrimEnd('\')
    $dstNorm = $dstDir.TrimEnd('\')
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        try {
            if (Test-Path -LiteralPath $dstNorm) {
                Remove-Item -LiteralPath $dstNorm -Recurse -Force -ErrorAction Stop
            }
            [void][System.IO.Directory]::CreateDirectory($dstNorm)

            $sFiles = @(Get-ChildItem -LiteralPath $srcNorm -Recurse -File -Force -ErrorAction Stop | Sort-Object { $_.FullName.Substring($srcNorm.Length) })
            if ($sFiles.Count -eq 0) { return $false }

            $allMatch = $true
            foreach ($sf in $sFiles) {
                $rel    = $sf.FullName.Substring($srcNorm.Length).TrimStart('\')
                $dfPath = Join-Path $dstNorm $rel
                $dfDir  = Split-Path -Parent $dfPath
                if (-not [System.IO.Directory]::Exists($dfDir)) {
                    [void][System.IO.Directory]::CreateDirectory($dfDir)
                }
                [System.IO.File]::Copy($sf.FullName, $dfPath, $true)
                $h1 = (Get-FileHash -LiteralPath $sf.FullName -Algorithm SHA256 -ErrorAction Stop).Hash
                $h2 = (Get-FileHash -LiteralPath $dfPath -Algorithm SHA256 -ErrorAction Stop).Hash
                if ($h1 -ne $h2) { $allMatch = $false; break }
            }
            if ($allMatch) {
                $dFiles = @(Get-ChildItem -LiteralPath $dstNorm -Recurse -File -Force -ErrorAction Stop)
                if ($dFiles.Count -eq $sFiles.Count) { return $true }
            }
        } catch {
            if ($attempt -ge 3) { throw }
        }
        Start-Sleep -Milliseconds 250
    }
    return $false
}

function Is-PortGameRunning($port) {
    if (-not $port -or [string]::IsNullOrWhiteSpace($port.Exe)) { return $false }
    $procs = @(Get-Process -Name $port.Exe -ErrorAction SilentlyContinue)
    return ($procs.Count -gt 0)
}

function Load-ImageBrushNoLock([string]$imgPath, [double]$opacity = 1.0) {
    if ([string]::IsNullOrWhiteSpace($imgPath) -or (-not (Test-Path -LiteralPath $imgPath -PathType Leaf))) { return $null }
    try {
        $bytes = [IO.File]::ReadAllBytes($imgPath)
        $ms = New-Object System.IO.MemoryStream(,$bytes)
        $bi = New-Object System.Windows.Media.Imaging.BitmapImage
        $bi.BeginInit()
        $bi.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bi.StreamSource = $ms
        $bi.EndInit()
        $bi.Freeze()
        $ms.Dispose()
        $ib = New-Object System.Windows.Media.ImageBrush($bi)
        $ib.Stretch    = [System.Windows.Media.Stretch]::UniformToFill
        $ib.AlignmentX = [System.Windows.Media.AlignmentX]::Center
        $ib.AlignmentY = [System.Windows.Media.AlignmentY]::Center
        $ib.Opacity    = $opacity
        return $ib
    } catch {
        return $null
    }
}

# --- Gestión de la base local de partidas ---
function Get-AllArchivedSaves {
    $list = [System.Collections.Generic.List[object]]::new()
    $dirs = @(Get-ChildItem -LiteralPath $DbRoot -Directory -ErrorAction SilentlyContinue |
              Where-Object { -not $_.Name.StartsWith('._tmp_') } |
              Sort-Object Name)
    foreach ($d in $dirs) {
        $metaPath = Join-Path $d.FullName 'meta.json'
        $savesDir = Join-Path $d.FullName 'saves'
        if (-not (Test-Path -LiteralPath $savesDir -PathType Container)) { continue }

        $m = $null
        if (Test-Path -LiteralPath $metaPath -PathType Leaf) {
            try { $m = Get-Content -LiteralPath $metaPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
        }
        if (-not $m) {
            $ins = Inspect-SaveFolder $savesDir
            $parsedNum = 0
            if ($d.Name -match '^(\d+)') { $parsedNum = [int]$Matches[1] }
            $m = [pscustomobject]@{
                Id          = $d.Name
                Number      = $parsedNum
                MissionName = $ins.MissionName
                RawTitle    = $ins.RawTitle
                SaveType    = $ins.SaveType
                Slot        = $ins.Slot
                PortName    = (T 'ImportedNote')
                CapturedAt  = $d.CreationTime.ToString('yyyy-MM-dd HH:mm:ss')
                SaveTime    = if ($ins.LastWrite) { $ins.LastWrite.ToString('yyyy-MM-dd HH:mm:ss') } else { '-' }
                Sha256      = $ins.Sha256
                FileCount   = $ins.FileCount
                Note        = ''
                IsManualCap = $false
                Pinned      = $false
            }
        }
        $isPinned = $false
        if ($m.PSObject.Properties['Pinned']) { $isPinned = [bool]$m.Pinned }
        $list.Add([pscustomobject]@{
            FolderPath  = $d.FullName
            SavesPath   = $savesDir
            MetaPath    = $metaPath
            Id          = [string]$m.Id
            Number      = [int]$m.Number
            NumLabel    = ('#{0:D3}' -f [int]$m.Number)
            MissionName = [string]$m.MissionName
            DisplayMission  = (Format-DisplayMissionName ([string]$m.MissionName))
            RawTitle    = [string]$m.RawTitle
            SaveType    = [string]$m.SaveType
            DisplaySaveType = (Format-DisplaySaveType ([string]$m.SaveType))
            Slot        = [string]$m.Slot
            PortName    = [string]$m.PortName
            CapturedAt  = [string]$m.CapturedAt
            SaveTime    = [string]$m.SaveTime
            SaveTimeFmt = (Format-DisplayDateString ([string]$m.SaveTime))
            Sha256      = [string]$m.Sha256
            FileCount   = [int]$m.FileCount
            Note        = [string]$m.Note
            DisplayNote = (Format-DisplayNote ([string]$m.Note))
            IsManualCap = [bool]$m.IsManualCap
            Pinned      = $isPinned
            StateLabel  = ''
            RowState    = 'past'
        })
    }
    return $list
}

function Get-NextAppendNumber($archived) {
    $max = 0
    foreach ($a in $archived) {
        if ($a.Number -gt $max) { $max = $a.Number }
    }
    return ($max + 1)
}

# Busca el siguiente número disponible saltando automáticamente cualquier misión protegida (📌)
function Get-NextUnlockedSlotNumber([int]$startNum, $archived) {
    $n = [Math]::Max(1, $startNum)
    while ($true) {
        $hit = $archived | Where-Object { $_.Number -eq $n } | Select-Object -First 1
        if ($hit -and $hit.Pinned) { $n++ } else { return $n }
    }
}

function Write-SaveToSlot([int]$slotNumber, $port, $saveInfo, [bool]$isManualCapture = $false, [string]$customNote = '', $existingSlotItem = $null) {
    $now = Get-Date
    $stamp = $now.ToString('yyyy-MM-dd_HH-mm-ss')
    $safeMission = Get-SafeFolderName $saveInfo.MissionName 48
    $tag = if ($isManualCapture) { 'Manual' } else { Get-SafeFolderName $saveInfo.SaveType 16 }
    $folderName = ('{0:D3} - {1} - {2} - {3}' -f $slotNumber, $stamp, $tag, $safeMission)

    $tmpDir = Join-Path $DbRoot ('._tmp_' + [Guid]::NewGuid().ToString('N').Substring(0, 10))
    $tmpSaves = Join-Path $tmpDir 'saves'
    $ok = $false
    try {
        $ok = Copy-FolderVerified $port.Saves $tmpSaves
    } catch {
        $ok = $false
    }
    if (-not $ok) {
        if (Test-Path -LiteralPath $tmpDir) { Remove-Item -LiteralPath $tmpDir -Recurse -Force -ErrorAction SilentlyContinue }
        return [pscustomobject]@{ Status = 'error'; Number = $slotNumber; Replaced = $false; UpdatedSame = $false; Message = (T 'MsgCopyError') }
    }

    $wasReplaced = $false
    $updatedSame = $false
    if ($existingSlotItem -and (Test-Path -LiteralPath $existingSlotItem.FolderPath -PathType Container)) {
        New-Item -ItemType Directory -Force $ReplacedRoot | Out-Null
        $oldLeaf = Split-Path -Leaf $existingSlotItem.FolderPath
        $bakName = $now.ToString('yyyyMMdd-HHmmss') + '_' + $oldLeaf
        $bakDst  = Join-Path $ReplacedRoot $bakName
        if (Test-Path -LiteralPath $bakDst) {
            $bakDst = $bakDst + '_' + [Guid]::NewGuid().ToString('N').Substring(0, 4)
        }
        Move-Item -LiteralPath $existingSlotItem.FolderPath -Destination $bakDst -Force
        $wasReplaced = $true
        $updatedSame = ($existingSlotItem.MissionName -ieq $saveInfo.MissionName)
    }

    $finalDir = Join-Path $DbRoot $folderName
    if (Test-Path -LiteralPath $finalDir) {
        $folderName = $folderName + '_' + $now.ToString('fff')
        $finalDir = Join-Path $DbRoot $folderName
    }
    Move-Item -LiteralPath $tmpDir -Destination $finalDir -Force

    $keepNote = if ($customNote) { $customNote } elseif ($updatedSame -and $existingSlotItem) { $existingSlotItem.Note } else { '' }
    $meta = [pscustomobject]@{
        Id          = $folderName
        Number      = $slotNumber
        MissionName = $saveInfo.MissionName
        RawTitle    = $saveInfo.RawTitle
        SaveType    = if ($isManualCapture) { (T 'SaveTypeManualCap') } else { $saveInfo.SaveType }
        Slot        = $saveInfo.Slot
        PortName    = $port.Name
        CapturedAt  = $now.ToString('yyyy-MM-dd HH:mm:ss')
        SaveTime    = if ($saveInfo.LastWrite) { $saveInfo.LastWrite.ToString('yyyy-MM-dd HH:mm:ss') } else { $now.ToString('yyyy-MM-dd HH:mm:ss') }
        Sha256      = $saveInfo.Sha256
        FileCount   = $saveInfo.FileCount
        Note        = $keepNote
        IsManualCap = $isManualCapture
        Pinned      = $false
    }
    $meta | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath (Join-Path $finalDir 'meta.json') -Encoding UTF8

    $numTag = '#{0:D3}' -f $slotNumber
    $msg = if ($updatedSame) {
        TF 'SavedSameFmt' @($numTag, $saveInfo.MissionName)
    } elseif ($wasReplaced) {
        TF 'SavedReplaceFmt' @($numTag, $saveInfo.MissionName)
    } else {
        TF 'SavedNewFmt' @($numTag, $saveInfo.MissionName)
    }
    return [pscustomobject]@{
        Status      = 'saved'
        Number      = $slotNumber
        Replaced    = $wasReplaced
        UpdatedSame = $updatedSame
        Message     = $msg
    }
}

function Record-GameplaySave($port, $saveInfo, [string]$customNote = '') {
    if (-not $saveInfo.HasSave -or [string]::IsNullOrEmpty($saveInfo.Sha256)) {
        return [pscustomobject]@{ Status = 'empty'; Number = 0; Message = (T 'MsgNoActiveSave') }
    }

    $archived = @(Get-AllArchivedSaves)
    $curNum   = Get-ActiveCursor $port.Id
    $curItem  = $archived | Where-Object { $_.Number -eq $curNum } | Select-Object -First 1

    # 1. Deduplicación global por SHA-256: si este archivo exacto ya existe en la lista (ej. al cambiar de port),
    #    no se vuelve a archivar encima de otra misión; solo apuntamos el cursor a ese slot existente.
    $exactMatch = $archived | Where-Object { $_.Sha256 -eq $saveInfo.Sha256 } | Select-Object -First 1
    if ($exactMatch) {
        if ($exactMatch.Number -ne $curNum) { Set-ActiveCursor $port.Id $exactMatch.Number }
        return [pscustomobject]@{ Status = 'duplicate'; Number = $exactMatch.Number; Message = (TF 'FooterNoChangeFmt' @($exactMatch.NumLabel)) }
    }

    if ($curItem -and (-not $curItem.IsManualCap) -and (-not $curItem.Pinned) -and ($curItem.MissionName -ieq $saveInfo.MissionName)) {
        $targetNum = $curNum
    } else {
        $targetNum = Get-NextUnlockedSlotNumber ($curNum + 1) $archived
        # Evitar dos slots seguidos con el mismo nombre de misión si el slot posterior ya corresponde a esta misión
        $existingCand = $archived | Where-Object { $_.Number -eq $targetNum } | Select-Object -First 1
        if ($existingCand -and ($existingCand.MissionName -ine $saveInfo.MissionName)) {
            $sameLater = $archived | Where-Object {
                $_.Number -gt $targetNum -and (-not $_.Pinned) -and (-not $_.IsManualCap) -and ($_.MissionName -ieq $saveInfo.MissionName)
            } | Sort-Object Number | Select-Object -First 1
            if ($sameLater) {
                $targetNum = $sameLater.Number
            }
        }
    }

    $existingTarget = $archived | Where-Object { $_.Number -eq $targetNum } | Select-Object -First 1
    $res = Write-SaveToSlot $targetNum $port $saveInfo $false $customNote $existingTarget
    if ($res.Status -eq 'saved') {
        Set-ActiveCursor $port.Id $targetNum
    }
    return $res
}

function Append-SaveSnapshot($port, $saveInfo, [bool]$isManualCapture = $true, [string]$customNote = '', [bool]$allowDuplicate = $false) {
    if (-not $saveInfo.HasSave -or [string]::IsNullOrEmpty($saveInfo.Sha256)) {
        return [pscustomobject]@{ Status = 'empty'; Number = 0; Message = (T 'MsgNoActiveSave') }
    }
    $archived = @(Get-AllArchivedSaves)
    if (-not $allowDuplicate) {
        $dup = $archived | Where-Object { $_.Sha256 -eq $saveInfo.Sha256 } | Select-Object -First 1
        if ($dup) {
            return [pscustomobject]@{ Status = 'duplicate'; Number = $dup.Number; Message = (TF 'FooterAlreadyFmt' @($dup.NumLabel, $dup.MissionName)) }
        }
    }
    $nextNum = Get-NextAppendNumber $archived
    return (Write-SaveToSlot $nextNum $port $saveInfo $isManualCapture $customNote $null)
}

# --- Diálogo oscuro Vice City para texto ---
function Show-DarkInputDialog([string]$title, [string]$label1, [string]$val1, [string]$label2 = '', [string]$val2 = '') {
    $has2 = -not [string]::IsNullOrEmpty($label2)
    $h = if ($has2) { 275 } else { 198 }
    $escTitle  = [Security.SecurityElement]::Escape($title)
    $escLabel1 = [Security.SecurityElement]::Escape($label1)
    $escLabel2 = [Security.SecurityElement]::Escape($label2)
    $escCancel = [Security.SecurityElement]::Escape((T 'MsgCancel'))
    $escSave   = [Security.SecurityElement]::Escape((T 'MsgSave'))
    [xml]$dx = @"
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="$escTitle" Width="465" Height="$h" WindowStartupLocation="CenterOwner"
        ResizeMode="NoResize" Background="#160F24" Foreground="#F6F1FC" FontFamily="Segoe UI">
    <Grid Margin="18">
        <Grid.RowDefinitions>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="Auto"/>
            <RowDefinition Height="*"/>
            <RowDefinition Height="Auto"/>
        </Grid.RowDefinitions>
        <TextBlock Grid.Row="0" Text="$escLabel1" Foreground="#B7A7CE" FontSize="12" Margin="0,0,0,6"/>
        <TextBox Name="Txt1" Grid.Row="1" Background="#201635" Foreground="#FFFFFF" BorderBrush="#49326E"
                 CaretBrush="#FF5C93" Padding="9,7" FontSize="13"/>
        <TextBlock Name="Lbl2" Grid.Row="2" Text="$escLabel2" Foreground="#B7A7CE" FontSize="12" Margin="0,12,0,6"/>
        <TextBox Name="Txt2" Grid.Row="3" Background="#201635" Foreground="#FFFFFF" BorderBrush="#49326E"
                 CaretBrush="#FF5C93" Padding="9,7" FontSize="13"/>
        <StackPanel Grid.Row="5" Orientation="Horizontal" HorizontalAlignment="Right" Margin="0,14,0,0">
            <Button Name="BtnCancel" Content="$escCancel" Width="98" Height="33" Margin="0,0,10,0"
                    Background="#251A3B" Foreground="#DDD4EA" BorderBrush="#412F63" BorderThickness="1" Cursor="Hand"/>
            <Button Name="BtnOk" Content="$escSave" Width="110" Height="33" Foreground="White" FontWeight="SemiBold" BorderThickness="0" Cursor="Hand">
                <Button.Background>
                    <LinearGradientBrush StartPoint="0,0.5" EndPoint="1,0.5">
                        <GradientStop Color="#FF9353" Offset="0"/>
                        <GradientStop Color="#FF2E88" Offset="1"/>
                    </LinearGradientBrush>
                </Button.Background>
            </Button>
        </StackPanel>
    </Grid>
</Window>
"@
    $dlg = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $dx))
    $dlg.Owner = $Window
    $t1 = $dlg.FindName('Txt1'); $t1.Text = $val1
    $l2 = $dlg.FindName('Lbl2'); $t2 = $dlg.FindName('Txt2'); $t2.Text = $val2
    if (-not $has2) {
        $l2.Visibility = 'Collapsed'
        $t2.Visibility = 'Collapsed'
    }
    $script:dlgAccepted = $false
    $dlg.FindName('BtnOk').Add_Click({ $script:dlgAccepted = $true; $dlg.Close() })
    $dlg.FindName('BtnCancel').Add_Click({ $dlg.Close() })
    $t1.Focus(); $t1.SelectAll()
    $null = $dlg.ShowDialog()
    if ($script:dlgAccepted) {
        return [pscustomobject]@{ Ok = $true; Val1 = $t1.Text.Trim(); Val2 = $t2.Text.Trim() }
    }
    return [pscustomobject]@{ Ok = $false; Val1 = ''; Val2 = '' }
}

# --- XAML Principal (Diseño Vice City Sunset · Bilingüe ES / EN) ---
[xml]$MainXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="GTA VI · Gestor de partidas"
        Width="1120" Height="805" MinWidth="960" MinHeight="745"
        WindowStartupLocation="CenterScreen"
        WindowStyle="None" ResizeMode="CanResizeWithGrip"
        Background="#140D22" Foreground="#F6F1FC" FontFamily="Segoe UI">

    <WindowChrome.WindowChrome>
        <WindowChrome CaptionHeight="38" CornerRadius="0" GlassFrameThickness="0" ResizeBorderThickness="6"/>
    </WindowChrome.WindowChrome>

    <Window.Resources>
        <LinearGradientBrush x:Key="ViceSunsetBrush" StartPoint="0,0.5" EndPoint="1,0.5">
            <GradientStop Color="#FF9B54" Offset="0"/>
            <GradientStop Color="#FF5A80" Offset="0.52"/>
            <GradientStop Color="#FF2285" Offset="1"/>
        </LinearGradientBrush>

        <LinearGradientBrush x:Key="ViceSunsetHover" StartPoint="0,0.5" EndPoint="1,0.5">
            <GradientStop Color="#FFB06F" Offset="0"/>
            <GradientStop Color="#FF7092" Offset="0.52"/>
            <GradientStop Color="#FF4098" Offset="1"/>
        </LinearGradientBrush>

        <LinearGradientBrush x:Key="HeroBorderBrush" StartPoint="0,0" EndPoint="1,1">
            <GradientStop Color="#FF7E66" Offset="0"/>
            <GradientStop Color="#CC3B8C" Offset="0.48"/>
            <GradientStop Color="#5E318A" Offset="1"/>
        </LinearGradientBrush>

        <LinearGradientBrush x:Key="PrincipalRowBrush" StartPoint="0,0.5" EndPoint="1,0.5">
            <GradientStop Color="#9B1C5C" Offset="0"/>
            <GradientStop Color="#6E194D" Offset="0.55"/>
            <GradientStop Color="#4C1744" Offset="1"/>
        </LinearGradientBrush>

        <Style x:Key="TitleBarBtn" TargetType="Button">
            <Setter Property="Width" Value="42"/>
            <Setter Property="Height" Value="34"/>
            <Setter Property="Background" Value="Transparent"/>
            <Setter Property="Foreground" Value="#B9A9D1"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="WindowChrome.IsHitTestVisibleInChrome" Value="True"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#2A1D42"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="TitleBarCloseBtn" TargetType="Button" BasedOn="{StaticResource TitleBarBtn}">
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#C82850"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="SunsetPrimaryButton" TargetType="Button">
            <Setter Property="Background" Value="{StaticResource ViceSunsetBrush}"/>
            <Setter Property="Foreground" Value="White"/>
            <Setter Property="FontWeight" Value="Bold"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="Padding" Value="20,9"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="8" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="{StaticResource ViceSunsetHover}"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="SunsetActionButton" TargetType="Button" BasedOn="{StaticResource SunsetPrimaryButton}">
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="Padding" Value="16,8"/>
        </Style>

        <Style x:Key="ViceGhostButton" TargetType="Button">
            <Setter Property="Background" Value="#CC221838"/>
            <Setter Property="Foreground" Value="#EAE2F5"/>
            <Setter Property="FontWeight" Value="Medium"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="Padding" Value="13,7"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="BorderBrush" Value="#463268"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#31224F"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#FF4B8E"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="ViceDangerButton" TargetType="Button" BasedOn="{StaticResource ViceGhostButton}">
            <Setter Property="Foreground" Value="#FF8DA1"/>
            <Setter Property="BorderBrush" Value="#66273F"/>
            <Setter Property="Background" Value="#2D1423"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7" Padding="{TemplateBinding Padding}">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#461930"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#FF5277"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="ComboBoxItem">
            <Setter Property="Background" Value="#1B122E"/>
            <Setter Property="Foreground" Value="#F3ECFC"/>
            <Setter Property="Padding" Value="10,7"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBoxItem">
                        <Border x:Name="Bd" Background="{TemplateBinding Background}" Padding="{TemplateBinding Padding}">
                            <ContentPresenter VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsHighlighted" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#312052"/>
                            </Trigger>
                            <Trigger Property="IsSelected" Value="True">
                                <Setter TargetName="Bd" Property="Background" Value="#6E194D"/>
                                <Setter Property="Foreground" Value="#FFFFFF"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="ComboBox">
            <Setter Property="Background" Value="#201636"/>
            <Setter Property="Foreground" Value="#F3ECFC"/>
            <Setter Property="BorderBrush" Value="#433066"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="Padding" Value="10,5"/>
            <Setter Property="FontSize" Value="12.5"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="ComboBox">
                        <Grid>
                            <ToggleButton x:Name="ToggleButton" Focusable="False" ClickMode="Press"
                                          IsChecked="{Binding IsDropDownOpen, Mode=TwoWay, RelativeSource={RelativeSource TemplatedParent}}">
                                <ToggleButton.Template>
                                    <ControlTemplate TargetType="ToggleButton">
                                        <Border x:Name="Border" Background="#201636" BorderBrush="#433066" BorderThickness="1" CornerRadius="7">
                                            <Grid>
                                                <Grid.ColumnDefinitions>
                                                    <ColumnDefinition Width="*"/>
                                                    <ColumnDefinition Width="26"/>
                                                </Grid.ColumnDefinitions>
                                                <Path Grid.Column="1" HorizontalAlignment="Center" VerticalAlignment="Center"
                                                      Data="M 0 0 L 4 4 L 8 0 Z" Fill="#B7A4D4"/>
                                            </Grid>
                                        </Border>
                                        <ControlTemplate.Triggers>
                                            <Trigger Property="IsMouseOver" Value="True">
                                                <Setter TargetName="Border" Property="BorderBrush" Value="#FF4B8E"/>
                                                <Setter TargetName="Border" Property="Background" Value="#2A1D47"/>
                                            </Trigger>
                                        </ControlTemplate.Triggers>
                                    </ControlTemplate>
                                </ToggleButton.Template>
                            </ToggleButton>
                            <ContentPresenter x:Name="ContentSite" IsHitTestVisible="False"
                                              Content="{TemplateBinding SelectionBoxItem}"
                                              ContentTemplate="{TemplateBinding SelectionBoxItemTemplate}"
                                              Margin="11,0,28,0" VerticalAlignment="Center" HorizontalAlignment="Left"/>
                            <Popup x:Name="Popup" Placement="Bottom" IsOpen="{TemplateBinding IsDropDownOpen}"
                                   AllowsTransparency="True" Focusable="False" PopupAnimation="Fade">
                                <Border Margin="0,4,0,0" Background="#1B122E" BorderBrush="#52387D" BorderThickness="1" CornerRadius="7"
                                        MinWidth="{TemplateBinding ActualWidth}" MaxHeight="260">
                                    <ScrollViewer VerticalScrollBarVisibility="Auto">
                                        <StackPanel IsItemsHost="True" KeyboardNavigation.DirectionalNavigation="Contained"/>
                                    </ScrollViewer>
                                </Border>
                            </Popup>
                        </Grid>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style TargetType="DataGridColumnHeader">
            <Setter Property="Background" Value="#1E1433"/>
            <Setter Property="Foreground" Value="#B09EC9"/>
            <Setter Property="FontWeight" Value="SemiBold"/>
            <Setter Property="FontSize" Value="12"/>
            <Setter Property="Padding" Value="12,10"/>
            <Setter Property="BorderThickness" Value="0,0,0,1"/>
            <Setter Property="BorderBrush" Value="#31224D"/>
        </Style>

        <Style TargetType="DataGridRow">
            <Setter Property="Background" Value="#171026"/>
            <Setter Property="Foreground" Value="#EFE8FA"/>
            <Setter Property="FontSize" Value="13"/>
            <Setter Property="BorderThickness" Value="0,0,0,1"/>
            <Setter Property="BorderBrush" Value="#24193B"/>
            <Style.Triggers>
                <DataTrigger Binding="{Binding RowState}" Value="principal">
                    <Setter Property="Background" Value="{StaticResource PrincipalRowBrush}"/>
                    <Setter Property="Foreground" Value="#FFFFFF"/>
                    <Setter Property="FontWeight" Value="SemiBold"/>
                    <Setter Property="BorderBrush" Value="#FF3E94"/>
                    <Setter Property="BorderThickness" Value="3,0,0,1"/>
                </DataTrigger>
                <DataTrigger Binding="{Binding RowState}" Value="pinned">
                    <Setter Property="Background" Value="#24193A"/>
                    <Setter Property="Foreground" Value="#FDE68A"/>
                    <Setter Property="BorderBrush" Value="#F59E0B"/>
                    <Setter Property="BorderThickness" Value="3,0,0,1"/>
                </DataTrigger>
                <DataTrigger Binding="{Binding RowState}" Value="next">
                    <Setter Property="Background" Value="#22193E"/>
                    <Setter Property="Foreground" Value="#C4B5FD"/>
                </DataTrigger>
                <DataTrigger Binding="{Binding RowState}" Value="future">
                    <Setter Property="Foreground" Value="#9A8BB5"/>
                </DataTrigger>
                <Trigger Property="IsMouseOver" Value="True">
                    <Setter Property="Background" Value="#291D42"/>
                </Trigger>
                <Trigger Property="IsSelected" Value="True">
                    <Setter Property="Background" Value="#6F1B52"/>
                    <Setter Property="Foreground" Value="#FFFFFF"/>
                </Trigger>
            </Style.Triggers>
        </Style>

        <Style TargetType="DataGridCell">
            <Setter Property="Padding" Value="12,7.5"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="VerticalAlignment" Value="Center"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="DataGridCell">
                        <Border Padding="{TemplateBinding Padding}" Background="{TemplateBinding Background}">
                            <ContentPresenter VerticalAlignment="Center"/>
                        </Border>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <Border BorderBrush="#352354" BorderThickness="1">
        <Grid>
            <Grid.Background>
                <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                    <GradientStop Color="#160F26" Offset="0"/>
                    <GradientStop Color="#120B1F" Offset="1"/>
                </LinearGradientBrush>
            </Grid.Background>
            <Grid.RowDefinitions>
                <RowDefinition Height="36"/>
                <RowDefinition Height="*"/>
            </Grid.RowDefinitions>

            <!-- 0. BARRA DE TÍTULO OSCURA -->
            <Grid Grid.Row="0" Background="#120C1F">
                <Grid.ColumnDefinitions>
                    <ColumnDefinition Width="*"/>
                    <ColumnDefinition Width="Auto"/>
                </Grid.ColumnDefinitions>
                <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="14,0,0,0">
                    <Grid Width="16" Height="16" Margin="0,0,8,0">
                        <Ellipse>
                            <Ellipse.Fill>
                                <LinearGradientBrush StartPoint="0,0" EndPoint="0,1">
                                    <GradientStop Color="#FFB15E" Offset="0"/>
                                    <GradientStop Color="#FF2A85" Offset="1"/>
                                </LinearGradientBrush>
                            </Ellipse.Fill>
                        </Ellipse>
                        <Path Data="M 8,15 L 8.5,8 C 6,7 4,8.5 3.2,9.5 C 4.5,6.8 6.8,6.2 8.2,6.8 C 6.6,5 4.8,4.6 3.5,5.3 C 5.5,3.5 7.8,4.2 8.7,5.8 C 9.2,4.2 11.4,3.5 13,5 C 11.5,4.7 10,5.2 9.4,6.7 C 11,6.2 12.8,7 13.5,8.8 C 12.2,7.8 10.6,7.5 9.3,8.1 L 9.8,15 Z"
                              Fill="#160F26" Stretch="Uniform" Margin="2,2,2,0"/>
                    </Grid>
                    <TextBlock Name="TxtWinTitle" Text="GTA VI · Gestor de partidas" Foreground="#D7CBE8" FontSize="12" VerticalAlignment="Center"/>
                </StackPanel>
                <StackPanel Grid.Column="1" Orientation="Horizontal">
                    <Button Name="BtnWinMin" Content="─" Style="{StaticResource TitleBarBtn}"/>
                    <Button Name="BtnWinMax" Content="□" Style="{StaticResource TitleBarBtn}"/>
                    <Button Name="BtnWinClose" Content="✕" Style="{StaticResource TitleBarCloseBtn}"/>
                </StackPanel>
            </Grid>

            <!-- CONTENIDO PRINCIPAL -->
            <Grid Grid.Row="1" Margin="20,12,20,16">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <!-- 1. ENCABEZADO VICE CITY + SELECTOR ES/EN -->
                <Grid Grid.Row="0" Margin="0,0,0,14">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>

                    <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                        <Grid Width="46" Height="46" Margin="0,0,14,0">
                            <Ellipse>
                                <Ellipse.Fill>
                                    <LinearGradientBrush StartPoint="0.5,0" EndPoint="0.5,1">
                                        <GradientStop Color="#FFB963" Offset="0"/>
                                        <GradientStop Color="#FF6C76" Offset="0.48"/>
                                        <GradientStop Color="#E81E7C" Offset="1"/>
                                    </LinearGradientBrush>
                                </Ellipse.Fill>
                            </Ellipse>
                            <Rectangle Height="2" VerticalAlignment="Bottom" Margin="5,0,5,11" Fill="#160F26" Opacity="0.38"/>
                            <Rectangle Height="2.2" VerticalAlignment="Bottom" Margin="8,0,8,6" Fill="#160F26" Opacity="0.48"/>
                            <Path Data="M 22,42 L 24,22 C 18,20 12,23 9,26 C 12,18.5 18.5,17 22.8,18.5 C 18.2,13.5 13,12.5 9.5,14.5 C 14.5,9.5 21,11.2 24.2,16 C 25.6,11.2 31.8,9.5 36.2,13.8 C 32.2,12.8 28.2,14.2 26.2,18.2 C 30.8,16.8 35.8,19.2 37.8,24.2 C 34.2,21.5 29.8,20.8 26.2,22.2 L 28,42 Z"
                                  Fill="#150D24" Stretch="Uniform" Margin="7,6,7,0"/>
                        </Grid>

                        <StackPanel VerticalAlignment="Center">
                            <TextBlock Name="TxtHeaderTitle" Text="GESTOR DE PARTIDAS" FontSize="24" FontWeight="ExtraBold" Foreground="#FFFFFF" LineHeight="24"/>
                            <TextBlock Name="TxtHeaderSubtitle" Text="GTA VI" FontSize="12.5" FontWeight="SemiBold" Foreground="#A794C4" Margin="1,1,0,0"/>
                        </StackPanel>
                    </StackPanel>

                    <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                        <ComboBox Name="CmbPort" Width="215" Height="34" Margin="0,0,6,0" VerticalContentAlignment="Center"/>
                        <Button Name="BtnAddPort" Content="+" Style="{StaticResource ViceGhostButton}" Width="34" Height="34" Padding="0" FontSize="16" FontWeight="Bold" Margin="0,0,10,0"/>
                        <Border Name="WatchPill" CornerRadius="17" Padding="12,6" Background="#122B27" BorderBrush="#236652" BorderThickness="1" Margin="0,0,10,0">
                            <TextBlock Name="TxtWatchState" Text="● Vigilando" Foreground="#4ADE80" FontSize="12" FontWeight="SemiBold"/>
                        </Border>
                        <!-- Selector de idioma ES / EN + Botón de ayuda (?) -->
                        <Border Background="#1D1431" BorderBrush="#433066" BorderThickness="1" CornerRadius="7" Padding="2" Height="34" Margin="0,0,8,0">
                            <StackPanel Orientation="Horizontal">
                                <Button Name="BtnLangEs" Content="ES" Width="34" Height="28" FontSize="11.5" FontWeight="Bold" BorderThickness="0" Cursor="Hand" Background="#6E194D" Foreground="#FFFFFF"/>
                                <Button Name="BtnLangEn" Content="EN" Width="34" Height="28" FontSize="11.5" FontWeight="Bold" BorderThickness="0" Cursor="Hand" Background="Transparent" Foreground="#A794C4"/>
                            </StackPanel>
                        </Border>
                        <Button Name="BtnHelp" Content="?" Style="{StaticResource ViceGhostButton}" Width="34" Height="34" Padding="0" FontSize="14.5" FontWeight="Bold"/>
                    </StackPanel>
                </Grid>

                <!-- 2. TARJETA HERO: PARTIDA ACTUAL + BANNER VICE CITY -->
                <Border Grid.Row="1" Height="144" BorderBrush="{StaticResource HeroBorderBrush}" BorderThickness="1.3" CornerRadius="12" Margin="0,0,0,16" Background="#1B122C">
                    <Border Name="HeroBannerBg" CornerRadius="11" Background="#1B122C">
                        <Border CornerRadius="11">
                            <Border.Background>
                                <LinearGradientBrush StartPoint="0,0.5" EndPoint="1,0.5">
                                    <GradientStop Color="#FA19102A" Offset="0"/>
                                    <GradientStop Color="#D819102A" Offset="0.27"/>
                                    <GradientStop Color="#2019102A" Offset="0.52"/>
                                    <GradientStop Color="#CC19102A" Offset="0.75"/>
                                    <GradientStop Color="#F419102A" Offset="1"/>
                                </LinearGradientBrush>
                            </Border.Background>

                            <Grid Margin="20,13">
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>

                                <StackPanel Grid.Column="0" VerticalAlignment="Center">
                                    <StackPanel Orientation="Horizontal" Margin="0,0,0,6">
                                        <Border Background="#9932162A" BorderBrush="#E86E7D" BorderThickness="1" CornerRadius="6" Padding="10,2.5" Margin="0,0,12,0">
                                            <TextBlock Name="TxtPrincipalBadge" Text="PARTIDA ACTUAL · #001" Foreground="#FFC2B0" FontSize="11" FontWeight="Bold"/>
                                        </Border>
                                        <TextBlock Name="TxtGameRunState" Text="● Listo para jugar" Foreground="#4ADE80" FontSize="12" FontWeight="Medium" VerticalAlignment="Center"/>
                                    </StackPanel>

                                    <TextBlock Name="TxtActiveMission" Text="..." FontSize="26" FontWeight="ExtraBold" Foreground="#FFFFFF" TextTrimming="CharacterEllipsis"/>
                                    <TextBlock Name="TxtActiveDetails" Text="" FontSize="12.5" Foreground="#D4C7E6" Margin="0,3,0,0"/>
                                    <TextBlock Name="TxtNextAction" Text="" FontSize="11.5" Foreground="#FFB88A" FontWeight="SemiBold" Margin="0,4,0,0" TextTrimming="CharacterEllipsis"/>
                                </StackPanel>

                                <StackPanel Grid.Column="1" Orientation="Vertical" VerticalAlignment="Center" Margin="20,0,0,0" Width="292">
                                    <Button Name="BtnPlay" Content="▶   Jugar ahora" Style="{StaticResource SunsetPrimaryButton}" Height="38" Padding="18,6" Margin="0,0,0,7"/>
                                    <Grid Margin="0,0,0,7">
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="8"/>
                                            <ColumnDefinition Width="*"/>
                                        </Grid.ColumnDefinitions>
                                        <Button Name="BtnCaptureNow" Grid.Column="0" Content="Guardar copia" Style="{StaticResource ViceGhostButton}" Height="30" Padding="8,2" FontSize="12"/>
                                        <Button Name="BtnStartFresh" Grid.Column="2" Content="Partida nueva" Style="{StaticResource ViceGhostButton}" Height="30" Padding="8,2" FontSize="12"/>
                                    </Grid>
                                    <Grid>
                                        <Grid.ColumnDefinitions>
                                            <ColumnDefinition Width="Auto"/>
                                            <ColumnDefinition Width="6"/>
                                            <ColumnDefinition Width="*"/>
                                            <ColumnDefinition Width="6"/>
                                            <ColumnDefinition Width="Auto"/>
                                        </Grid.ColumnDefinitions>
                                        <Button Name="BtnToggleOverlay" Grid.Column="0" Content="Overlay (F2)" Style="{StaticResource ViceGhostButton}" Height="28" Padding="9,2" FontSize="11.5"/>
                                        <ComboBox Name="CmbOverlayCorner" Grid.Column="2" Height="28" FontSize="11.5" VerticalContentAlignment="Center"/>
                                        <Button Name="BtnRefresh" Grid.Column="4" Content="Actualizar" Style="{StaticResource ViceGhostButton}" Height="28" Padding="9,2" FontSize="11.5"/>
                                    </Grid>
                                </StackPanel>
                            </Grid>
                        </Border>
                    </Border>
                </Border>

                <!-- 3. BARRA DE MISIONES -->
                <Grid Grid.Row="2" Margin="0,0,0,10">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>

                    <StackPanel Grid.Column="0" Orientation="Horizontal" VerticalAlignment="Center">
                        <TextBlock Name="TxtCampaignTitle" Text="MIS MISIONES" FontSize="14" FontWeight="ExtraBold" Foreground="#FFFFFF" VerticalAlignment="Center"/>
                        <Border Background="#2D1D47" CornerRadius="12" Padding="11,3" Margin="12,0,0,0">
                            <TextBlock Name="TxtCounts" Text="0 partidas" FontSize="11.5" Foreground="#D4B8F5" FontWeight="SemiBold"/>
                        </Border>
                    </StackPanel>

                    <StackPanel Grid.Column="2" Orientation="Horizontal" VerticalAlignment="Center">
                        <Border Background="#1B132D" BorderBrush="#3D2B5E" BorderThickness="1" CornerRadius="7" Padding="9,0" Height="32">
                            <StackPanel Orientation="Horizontal" VerticalAlignment="Center">
                                <TextBlock Text="🔍" Foreground="#9A88B8" FontSize="12" VerticalAlignment="Center" Margin="0,0,6,0"/>
                                <TextBox Name="TxtSearch" Width="220" Background="Transparent" Foreground="#FFFFFF" BorderThickness="0"
                                         CaretBrush="#FF5C93" FontSize="12.5" VerticalContentAlignment="Center"/>
                            </StackPanel>
                        </Border>
                    </StackPanel>
                </Grid>

                <!-- 4. TABLA DE PARTIDAS (8 POR BLOQUE · SIN SCROLL VERTICAL) -->
                <Border Grid.Row="3" Background="#171026" BorderBrush="#352452" BorderThickness="1" CornerRadius="10" Padding="2">
                    <Grid>
                        <Grid.RowDefinitions>
                            <RowDefinition Height="*"/>
                            <RowDefinition Height="Auto"/>
                        </Grid.RowDefinitions>

                        <DataGrid Name="GridSaves" Grid.Row="0" AutoGenerateColumns="False" IsReadOnly="True" SelectionMode="Single" SelectionUnit="FullRow"
                                  Background="#171026" Foreground="#EFE8FA" BorderThickness="0"
                                  RowHeaderWidth="0" GridLinesVisibility="None" CanUserResizeRows="False"
                                  HeadersVisibility="Column"
                                  ScrollViewer.VerticalScrollBarVisibility="Disabled"
                                  ScrollViewer.HorizontalScrollBarVisibility="Disabled">
                            <DataGrid.Resources>
                                <SolidColorBrush x:Key="{x:Static SystemColors.HighlightBrushKey}" Color="#6F1B52"/>
                                <SolidColorBrush x:Key="{x:Static SystemColors.HighlightTextBrushKey}" Color="#FFFFFF"/>
                                <SolidColorBrush x:Key="{x:Static SystemColors.InactiveSelectionHighlightBrushKey}" Color="#4D1742"/>
                                <SolidColorBrush x:Key="{x:Static SystemColors.InactiveSelectionHighlightTextBrushKey}" Color="#FFFFFF"/>
                            </DataGrid.Resources>
                            <DataGrid.Columns>
                                <DataGridTextColumn Header="Estado" Binding="{Binding StateLabel}" Width="110"/>
                                <DataGridTextColumn Header="#" Binding="{Binding NumLabel}" Width="64"/>
                                <DataGridTextColumn Header="Misión / Guardado" Binding="{Binding DisplayMission}" Width="2*"/>
                                <DataGridTextColumn Header="Tipo" Binding="{Binding DisplaySaveType}" Width="118"/>
                                <DataGridTextColumn Header="Fecha" Binding="{Binding SaveTimeFmt}" Width="148"/>
                                <DataGridTextColumn Header="Port" Binding="{Binding PortName}" Width="1.5*"/>
                                <DataGridTextColumn Header="Nota" Binding="{Binding DisplayNote}" Width="1.3*"/>
                            </DataGrid.Columns>
                        </DataGrid>

                        <Border Grid.Row="1" Background="#1C1330" BorderBrush="#2E204A" BorderThickness="0,1,0,0" CornerRadius="0,0,8,8" Padding="12,6">
                            <Grid>
                                <Grid.ColumnDefinitions>
                                    <ColumnDefinition Width="*"/>
                                    <ColumnDefinition Width="Auto"/>
                                </Grid.ColumnDefinitions>
                                <TextBlock Name="TxtPageRange" Grid.Column="0" Text="" Foreground="#9B89BA" FontSize="11.5" VerticalAlignment="Center"/>
                                <StackPanel Grid.Column="1" Orientation="Horizontal" VerticalAlignment="Center">
                                    <Button Name="BtnPagePrev" Content="◀  Anterior" Style="{StaticResource ViceGhostButton}" Height="27" Padding="11,2" FontSize="11.5" Margin="0,0,8,0"/>
                                    <Border Background="#2A1C46" BorderBrush="#463268" BorderThickness="1" CornerRadius="6" Padding="11,3" Margin="0,0,8,0" VerticalAlignment="Center">
                                        <TextBlock Name="TxtPageInfo" Text="Página 1 / 1" Foreground="#E6DCF7" FontSize="11.5" FontWeight="SemiBold"/>
                                    </Border>
                                    <Button Name="BtnPageNext" Content="Siguiente  ▶" Style="{StaticResource ViceGhostButton}" Height="27" Padding="11,2" FontSize="11.5"/>
                                </StackPanel>
                            </Grid>
                        </Border>
                    </Grid>
                </Border>

                <!-- 5. BARRA DE ACCIONES INFERIOR -->
                <Grid Grid.Row="4" Margin="0,14,0,11">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>

                    <StackPanel Grid.Column="0" Orientation="Horizontal">
                        <Button Name="BtnSetPrincipal" Content="★  Usar esta partida" Style="{StaticResource SunsetActionButton}" Margin="0,0,10,0"/>
                        <Button Name="BtnTogglePin" Content="📌 Proteger" Style="{StaticResource ViceGhostButton}" Margin="0,0,8,0"/>
                        <Button Name="BtnRename" Content="Renombrar / Nota" Style="{StaticResource ViceGhostButton}" Margin="0,0,8,0"/>
                        <Button Name="BtnOpenFolder" Content="Ver carpeta" Style="{StaticResource ViceGhostButton}" Margin="0,0,8,0"/>
                        <Button Name="BtnDelete" Content="Quitar" Style="{StaticResource ViceDangerButton}"/>
                    </StackPanel>

                    <StackPanel Grid.Column="1" Orientation="Horizontal">
                        <Button Name="BtnOpenArchiveRoot" Content="Carpeta saves" Style="{StaticResource ViceGhostButton}"/>
                    </StackPanel>
                </Grid>

                <!-- 6. FOOTER CON NÚMERO DE VERSIÓN A LA IZQUIERDA -->
                <Border Grid.Row="5" Background="#19112A" BorderBrush="#2E2048" BorderThickness="1" CornerRadius="8" Padding="10,7">
                    <Grid>
                        <Grid.ColumnDefinitions>
                            <ColumnDefinition Width="Auto"/>
                            <ColumnDefinition Width="*"/>
                            <ColumnDefinition Width="Auto"/>
                        </Grid.ColumnDefinitions>
                        <Border Grid.Column="0" Background="#2A1C46" BorderBrush="#4D3575" BorderThickness="1" CornerRadius="5" Padding="8,2" Margin="0,0,12,0" VerticalAlignment="Center">
                            <TextBlock Name="TxtVersion" Text="v1.0.0" Foreground="#E2CCF9" FontSize="11" FontWeight="Bold"/>
                        </Border>
                        <TextBlock Name="TxtFooterLog" Grid.Column="1" Text="" Foreground="#B3A3CC" FontSize="12" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
                        <TextBlock Name="TxtDbPath" Grid.Column="2" Text="" Foreground="#746491" FontSize="11" VerticalAlignment="Center" Margin="14,0,0,0"/>
                    </Grid>
                </Border>
            </Grid>
        </Grid>
    </Border>
</Window>
'@

# --- Cargar ventana principal ---
$Window = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $MainXaml))

$TxtWinTitle       = $Window.FindName('TxtWinTitle')
$BtnWinMin         = $Window.FindName('BtnWinMin')
$BtnWinMax         = $Window.FindName('BtnWinMax')
$BtnWinClose       = $Window.FindName('BtnWinClose')
$TxtHeaderTitle    = $Window.FindName('TxtHeaderTitle')
$TxtHeaderSubtitle = $Window.FindName('TxtHeaderSubtitle')
$HeroBannerBg      = $Window.FindName('HeroBannerBg')
$CmbPort           = $Window.FindName('CmbPort')
$BtnAddPort        = $Window.FindName('BtnAddPort')
$WatchPill         = $Window.FindName('WatchPill')
$TxtWatchState     = $Window.FindName('TxtWatchState')
$BtnLangEs         = $Window.FindName('BtnLangEs')
$BtnLangEn         = $Window.FindName('BtnLangEn')
$BtnHelp           = $Window.FindName('BtnHelp')
$TxtPrincipalBadge = $Window.FindName('TxtPrincipalBadge')
$TxtGameRunState   = $Window.FindName('TxtGameRunState')
$TxtActiveMission  = $Window.FindName('TxtActiveMission')
$TxtActiveDetails  = $Window.FindName('TxtActiveDetails')
$TxtNextAction     = $Window.FindName('TxtNextAction')
$BtnPlay           = $Window.FindName('BtnPlay')
$BtnCaptureNow     = $Window.FindName('BtnCaptureNow')
$BtnStartFresh     = $Window.FindName('BtnStartFresh')
$BtnRefresh        = $Window.FindName('BtnRefresh')
$BtnToggleOverlay  = $Window.FindName('BtnToggleOverlay')
$CmbOverlayCorner  = $Window.FindName('CmbOverlayCorner')
$TxtCampaignTitle  = $Window.FindName('TxtCampaignTitle')
$TxtCounts         = $Window.FindName('TxtCounts')
$TxtSearch         = $Window.FindName('TxtSearch')
$GridSaves         = $Window.FindName('GridSaves')
$TxtPageRange      = $Window.FindName('TxtPageRange')
$BtnPagePrev       = $Window.FindName('BtnPagePrev')
$TxtPageInfo       = $Window.FindName('TxtPageInfo')
$BtnPageNext       = $Window.FindName('BtnPageNext')
$BtnSetPrincipal   = $Window.FindName('BtnSetPrincipal')
$BtnTogglePin      = $Window.FindName('BtnTogglePin')
$BtnRename         = $Window.FindName('BtnRename')
$BtnOpenFolder     = $Window.FindName('BtnOpenFolder')
$BtnDelete         = $Window.FindName('BtnDelete')
$BtnOpenArchiveRoot= $Window.FindName('BtnOpenArchiveRoot')
$TxtVersion        = $Window.FindName('TxtVersion')
$TxtFooterLog      = $Window.FindName('TxtFooterLog')
$TxtDbPath         = $Window.FindName('TxtDbPath')

$TxtVersion.Text = $script:AppVersion
$TxtDbPath.Text  = $DbRoot

# Cargar ícono Vice City (.ico) en la barra de tareas sin bloquear el archivo
if (Test-Path -LiteralPath $IconPath -PathType Leaf) {
    try {
        $icoBytes = [IO.File]::ReadAllBytes($IconPath)
        $icoMs = New-Object System.IO.MemoryStream(,$icoBytes)
        $Window.Icon = [System.Windows.Media.Imaging.BitmapFrame]::Create($icoMs, [System.Windows.Media.Imaging.BitmapCreateOptions]::None, [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad)
        $icoMs.Dispose()
    } catch { }
}

# Cargar banner Vice City
if (Test-Path -LiteralPath $BannerPath -PathType Leaf) {
    try {
        $bmp = New-Object System.Windows.Media.Imaging.BitmapImage
        $bmp.BeginInit()
        $bmp.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bmp.UriSource = New-Object System.Uri($BannerPath, [System.UriKind]::Absolute)
        $bmp.EndInit()
        $bmp.Freeze()
        $ib = New-Object System.Windows.Media.ImageBrush($bmp)
        $ib.Stretch    = [System.Windows.Media.Stretch]::UniformToFill
        $ib.AlignmentX = [System.Windows.Media.AlignmentX]::Center
        $ib.AlignmentY = [System.Windows.Media.AlignmentY]::Center
        $ib.Opacity    = 0.90
        $HeroBannerBg.Background = $ib
    } catch { }
}

$BtnWinMin.Add_Click({ $Window.WindowState = 'Minimized' })
$BtnWinMax.Add_Click({
    if ($Window.WindowState -eq 'Maximized') { $Window.WindowState = 'Normal'; $BtnWinMax.Content = '□' }
    else { $Window.WindowState = 'Maximized'; $BtnWinMax.Content = '❐' }
})
$BtnWinClose.Add_Click({ $Window.Close() })

$script:SuppressUiEvents = $false
$script:AvailablePorts   = @()

function Populate-PortsDropdown([string]$selectId = '') {
    $script:SuppressUiEvents = $true
    $script:AvailablePorts = @(Discover-AvailablePorts)
    $CmbPort.Items.Clear()
    foreach ($p in $script:AvailablePorts) { [void]$CmbPort.Items.Add($p.Name) }
    $targetId = if ($selectId) { $selectId } else { $script:Config.SelectedPortId }
    $selIdx = 0
    for ($i = 0; $i -lt $script:AvailablePorts.Count; $i++) {
        if ($script:AvailablePorts[$i].Id -eq $targetId) { $selIdx = $i; break }
    }
    if ($script:AvailablePorts.Count -gt 0) { $CmbPort.SelectedIndex = $selIdx }
    $script:SuppressUiEvents = $false
}

$script:CornerKeys = @('TopRight', 'TopLeft', 'BottomRight', 'BottomLeft')
function Populate-CornerDropdown {
    $script:SuppressUiEvents = $true
    $CmbOverlayCorner.Items.Clear()
    [void]$CmbOverlayCorner.Items.Add((T 'CornerTopRight'))
    [void]$CmbOverlayCorner.Items.Add((T 'CornerTopLeft'))
    [void]$CmbOverlayCorner.Items.Add((T 'CornerBottomRight'))
    [void]$CmbOverlayCorner.Items.Add((T 'CornerBottomLeft'))
    $cIdx = [Array]::IndexOf($script:CornerKeys, $script:Config.OverlayCorner)
    $CmbOverlayCorner.SelectedIndex = if ($cIdx -ge 0) { $cIdx } else { 0 }
    $script:SuppressUiEvents = $false
}

Populate-PortsDropdown
Populate-CornerDropdown
$script:Config.AutoWatch = $true
$script:Config.OverlayAutoToast = $true

# --- Ventana HUD Overlay (Vice City Sunset, Transparente, Click-Through, TopMost) ---
[xml]$OverlayXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="GTA6SaveHUD" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ShowActivated="False" Focusable="False"
        ResizeMode="NoResize" Width="376" SizeToContent="Height" FontFamily="Segoe UI">
    <Border Name="OvCard" Background="#E8150E24" BorderBrush="#CC5A3378" BorderThickness="1.2"
            CornerRadius="11" Margin="6">
        <Grid>
            <Grid.ColumnDefinitions>
                <ColumnDefinition Width="4"/>
                <ColumnDefinition Width="*"/>
            </Grid.ColumnDefinitions>
            <Border Name="OvAccentBar" Grid.Column="0" CornerRadius="10,0,0,10">
                <Border.Background>
                    <LinearGradientBrush StartPoint="0.5,0" EndPoint="0.5,1">
                        <GradientStop Color="#FF9B54" Offset="0"/>
                        <GradientStop Color="#FF2285" Offset="1"/>
                    </LinearGradientBrush>
                </Border.Background>
            </Border>
            <StackPanel Grid.Column="1" Margin="13,10,14,10">
                <Grid Margin="0,0,0,4">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                    </Grid.ColumnDefinitions>
                    <Border Background="#993A1830" BorderBrush="#FF6588" BorderThickness="1" CornerRadius="5" Padding="8,1.5">
                        <TextBlock Name="OvBadge" Text="★ ACTUAL · #001" Foreground="#FFC0AE" FontSize="10.5" FontWeight="Bold" TextWrapping="NoWrap"/>
                    </Border>
                    <TextBlock Name="OvWatch" Grid.Column="1" Text="● EN VIVO" Foreground="#4ADE80" FontSize="10.5" FontWeight="SemiBold"
                               VerticalAlignment="Center" Margin="8,0,8,0" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis"/>
                    <TextBlock Text="[F2]" Grid.Column="2" Foreground="#9A88B8" FontSize="10.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
                </Grid>
                <TextBlock Name="OvMission" Text="..." Foreground="#FFFFFF" FontSize="17" FontWeight="Bold" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis"/>
                <TextBlock Name="OvSub" Text="" Foreground="#C3B4DB" FontSize="11.5" Margin="0,2,0,0" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis"/>
                <TextBlock Name="OvNext" Text="" Foreground="#FFB88A" FontSize="11.5" FontWeight="SemiBold" Margin="0,5,0,0" TextWrapping="NoWrap" TextTrimming="CharacterEllipsis"/>
            </StackPanel>
        </Grid>
    </Border>
</Window>
'@
$OverlayWindow = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $OverlayXaml))
$OvAccentBar   = $OverlayWindow.FindName('OvAccentBar')
$OvBadge       = $OverlayWindow.FindName('OvBadge')
$OvWatch       = $OverlayWindow.FindName('OvWatch')
$OvMission     = $OverlayWindow.FindName('OvMission')
$OvSub         = $OverlayWindow.FindName('OvSub')
$OvNext        = $OverlayWindow.FindName('OvNext')

$script:OverlayHwnd       = [IntPtr]::Zero
$script:OverlayPinned     = $false
$script:OverlayToastText  = ''
$script:OverlayToastUntil = [DateTime]::MinValue

$OverlayWindow.Add_SourceInitialized({
    $script:OverlayHwnd = (New-Object System.Windows.Interop.WindowInteropHelper($OverlayWindow)).Handle
    [SaveMgrOverlayNative]::MakeOverlayClickThrough($script:OverlayHwnd)
    [SaveMgrOverlayNative]::AssertTopMostNoActivate($script:OverlayHwnd)
})

$OverlayToastTimer = New-Object System.Windows.Threading.DispatcherTimer
$OverlayToastTimer.Interval = [TimeSpan]::FromMilliseconds(5000)
$OverlayToastTimer.Add_Tick({
    $OverlayToastTimer.Stop()
    $script:OverlayToastText = ''
    if (-not $script:OverlayPinned) {
        $OverlayWindow.Hide()
    } else {
        Update-OverlayHudContent
    }
})

function Position-OverlayHud {
    $OverlayWindow.UpdateLayout()
    $w = if ($OverlayWindow.ActualWidth -gt 0) { $OverlayWindow.ActualWidth } else { 376 }
    $h = if ($OverlayWindow.ActualHeight -gt 0) { $OverlayWindow.ActualHeight } else { 114 }
    $sw = [System.Windows.SystemParameters]::PrimaryScreenWidth
    $sh = [System.Windows.SystemParameters]::PrimaryScreenHeight
    $pad = 22
    $targetL = $sw - $w - $pad
    $targetT = $pad
    switch ($script:Config.OverlayCorner) {
        'TopLeft'     { $targetL = $pad;            $targetT = $pad }
        'BottomRight' { $targetL = $sw - $w - $pad; $targetT = $sh - $h - ($pad + 36) }
        'BottomLeft'  { $targetL = $pad;            $targetT = $sh - $h - ($pad + 36) }
        default       { $targetL = $sw - $w - $pad; $targetT = $pad }
    }
    # Evitar solapamiento con el Smartphone si el usuario lo movió encima de la esquina del HUD
    if ($PhoneWindow -and $PhoneWindow.IsVisible) {
        $pL = $PhoneWindow.Left; $pT = $PhoneWindow.Top
        $pR = $pL + $PhoneWindow.Width; $pB = $pT + $PhoneWindow.Height
        $overlaps = ($targetL -lt $pR -and ($targetL + $w) -gt $pL -and $targetT -lt $pB -and ($targetT + $h) -gt $pT)
        if ($overlaps) {
            if ($targetL -gt ($sw / 2)) { $targetL = $pad } else { $targetL = $sw - $w - $pad }
        }
    }
    $OverlayWindow.Left = $targetL
    $OverlayWindow.Top  = $targetT
    $OverlayWindow.InvalidateVisual()
}

function Update-OverlayHudContent {
    $port = Get-CurrentPort
    $curNum = Get-ActiveCursor ''
    $principalItem = $script:AllArchived | Where-Object { $_.Number -eq $curNum } | Select-Object -First 1
    $info = $script:LastActiveInfo
    $conv = New-Object System.Windows.Media.BrushConverter

    if ($curNum -gt 0) {
        $OvBadge.Text = TF 'OvBadgeFmt' @($curNum)
    } else {
        $OvBadge.Text = T 'OvBadgeNew'
    }

    if ($script:Config.AutoWatch) {
        $OvWatch.Text = T 'OvWatchOn'
        $OvWatch.Foreground = $conv.ConvertFromString('#4ADE80')
    } else {
        $OvWatch.Text = T 'OvWatchOff'
        $OvWatch.Foreground = $conv.ConvertFromString('#A794C4')
    }

    $portLabel = if ($port) { $port.Name } else { 'GTA VI' }
    if ($principalItem) {
        $OvMission.Text = Format-DisplayMissionName $principalItem.MissionName
        $OvSub.Text = "$(Format-DisplaySaveType $principalItem.SaveType)  ·  $portLabel  ·  $($principalItem.SaveTimeFmt)"
    } elseif ($info -and $info.HasSave) {
        $OvMission.Text = Format-DisplayMissionName $info.MissionName
        $dtShort = if ($info.LastWrite) { $info.LastWrite.ToString('HH:mm:ss') } else { '-' }
        $OvSub.Text = "$(Format-DisplaySaveType $info.SaveType)  ·  $portLabel  ·  $dtShort"
    } else {
        $OvMission.Text = if ($info) { Format-DisplayMissionName $info.MissionName } else { T 'EmptySaveTitle' }
        $OvSub.Text = $portLabel
    }

    if (-not [string]::IsNullOrEmpty($script:OverlayToastText) -and (Get-Date) -lt $script:OverlayToastUntil) {
        $OvAccentBar.Background = $conv.ConvertFromString('#22C55E')
        $OvNext.Text = $script:OverlayToastText
        $OvNext.Foreground = $conv.ConvertFromString('#4ADE80')
    } else {
        $grad = New-Object System.Windows.Media.LinearGradientBrush
        $grad.StartPoint = New-Object System.Windows.Point(0.5, 0)
        $grad.EndPoint   = New-Object System.Windows.Point(0.5, 1)
        $grad.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.ColorConverter]::ConvertFromString('#FF9B54'), 0)))
        $grad.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.ColorConverter]::ConvertFromString('#FF2285'), 1)))
        $OvAccentBar.Background = $grad

        $nextNum = Get-NextUnlockedSlotNumber ($curNum + 1) $script:AllArchived
        $nextExisting = $script:AllArchived | Where-Object { $_.Number -eq $nextNum } | Select-Object -First 1
        if ($nextExisting) {
            $OvNext.Text = TF 'OvNextReplaceFmt' @($nextNum, (Format-DisplayMissionName $nextExisting.MissionName))
            $OvNext.Foreground = $conv.ConvertFromString('#FFB88A')
        } else {
            $OvNext.Text = TF 'OvNextCreateFmt' @($nextNum)
            $OvNext.Foreground = $conv.ConvertFromString('#D4B8F5')
        }
    }

    if ($OverlayWindow.IsVisible) {
        Position-OverlayHud
        [SaveMgrOverlayNative]::AssertTopMostNoActivate($script:OverlayHwnd)
    }
}

function Show-OverlayHud {
    Update-OverlayHudContent
    if (-not $OverlayWindow.IsVisible) {
        $OverlayWindow.Show()
    }
    Position-OverlayHud
    [SaveMgrOverlayNative]::AssertTopMostNoActivate($script:OverlayHwnd)
}

function Toggle-OverlayHud {
    $script:OverlayPinned = -not $script:OverlayPinned
    if ($script:OverlayPinned) {
        $OverlayToastTimer.Stop()
        Show-OverlayHud
        $BtnToggleOverlay.Content = T 'BtnHudOn'
        Set-Footer (T 'FooterHudOn') '#D4B8F5'
    } else {
        $OverlayToastTimer.Stop()
        $script:OverlayToastText = ''
        $OverlayWindow.Hide()
        $BtnToggleOverlay.Content = T 'BtnHud'
        Set-Footer (T 'FooterHudOff') '#9E8CB8'
    }
}

function Show-OverlaySaveToast([string]$toastMsg) {
    if (-not $script:Config.OverlayAutoToast -and -not $script:OverlayPinned) { return }
    $script:OverlayToastText  = $toastMsg
    $script:OverlayToastUntil = (Get-Date).AddSeconds(5)
    Show-OverlayHud
    $OverlayToastTimer.Stop()
    $OverlayToastTimer.Start()
}

# --- Ventana Overlay Smartphone Interactivo Vice City (F3) ---
[xml]$PhoneXaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="GTA6PhoneOverlay" WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ResizeMode="NoResize"
        Width="334" Height="674" FontFamily="Segoe UI">

    <Window.Resources>
        <LinearGradientBrush x:Key="PhoneSunsetBtn" StartPoint="0,0.5" EndPoint="1,0.5">
            <GradientStop Color="#FFA259" Offset="0"/>
            <GradientStop Color="#FF5A82" Offset="0.52"/>
            <GradientStop Color="#FF2285" Offset="1"/>
        </LinearGradientBrush>
        <LinearGradientBrush x:Key="PhoneSunsetBtnHover" StartPoint="0,0.5" EndPoint="1,0.5">
            <GradientStop Color="#FFB777" Offset="0"/>
            <GradientStop Color="#FF7396" Offset="0.52"/>
            <GradientStop Color="#FF459A" Offset="1"/>
        </LinearGradientBrush>
        <LinearGradientBrush x:Key="PhoneBorderRim" StartPoint="0,0" EndPoint="1,1">
            <GradientStop Color="#6D4B8C" Offset="0"/>
            <GradientStop Color="#3B234E" Offset="0.5"/>
            <GradientStop Color="#7E356B" Offset="1"/>
        </LinearGradientBrush>
        <LinearGradientBrush x:Key="PhoneHeroBorder" StartPoint="0,0" EndPoint="1,1">
            <GradientStop Color="#FF8B6B" Offset="0"/>
            <GradientStop Color="#E83A8E" Offset="0.6"/>
            <GradientStop Color="#7D43AD" Offset="1"/>
        </LinearGradientBrush>

        <Style x:Key="PhoneNavBtn" TargetType="Button">
            <Setter Property="Width" Value="34"/>
            <Setter Property="Height" Value="28"/>
            <Setter Property="Background" Value="#251A3D"/>
            <Setter Property="Foreground" Value="#E6DDF7"/>
            <Setter Property="BorderBrush" Value="#46326A"/>
            <Setter Property="BorderThickness" Value="1"/>
            <Setter Property="FontSize" Value="11"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}"
                                BorderThickness="{TemplateBinding BorderThickness}" CornerRadius="7">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="#37265A"/>
                                <Setter TargetName="bd" Property="BorderBrush" Value="#FF4B8E"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.35"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>

        <Style x:Key="PhoneLoadBtn" TargetType="Button">
            <Setter Property="Background" Value="{StaticResource PhoneSunsetBtn}"/>
            <Setter Property="Foreground" Value="#FFFFFF"/>
            <Setter Property="FontWeight" Value="Bold"/>
            <Setter Property="FontSize" Value="14"/>
            <Setter Property="Height" Value="43"/>
            <Setter Property="BorderThickness" Value="0"/>
            <Setter Property="Cursor" Value="Hand"/>
            <Setter Property="Template">
                <Setter.Value>
                    <ControlTemplate TargetType="Button">
                        <Border x:Name="bd" Background="{TemplateBinding Background}" CornerRadius="11">
                            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
                        </Border>
                        <ControlTemplate.Triggers>
                            <Trigger Property="IsMouseOver" Value="True">
                                <Setter TargetName="bd" Property="Background" Value="{StaticResource PhoneSunsetBtnHover}"/>
                            </Trigger>
                            <Trigger Property="IsEnabled" Value="False">
                                <Setter TargetName="bd" Property="Opacity" Value="0.45"/>
                            </Trigger>
                        </ControlTemplate.Triggers>
                    </ControlTemplate>
                </Setter.Value>
            </Setter>
        </Style>
    </Window.Resources>

    <!-- Marco exterior del Smartphone -->
    <Border Margin="8" CornerRadius="36" Background="#0A0612" BorderBrush="{StaticResource PhoneBorderRim}" BorderThickness="2" Padding="7">
        <Border.Effect>
            <DropShadowEffect Color="#000000" BlurRadius="22" ShadowDepth="4" Opacity="0.72"/>
        </Border.Effect>

        <!-- Pantalla interna Vice City -->
        <Border CornerRadius="29" Background="#130C21" ClipToBounds="True">
            <Grid Margin="14,10,14,10">
                <Grid.RowDefinitions>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="*"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                    <RowDefinition Height="Auto"/>
                </Grid.RowDefinitions>

                <!-- 1. Barra de estado + Dynamic Island -->
                <Grid Grid.Row="0" Margin="4,0,4,8">
                    <Grid.ColumnDefinitions>
                        <ColumnDefinition Width="*"/>
                        <ColumnDefinition Width="Auto"/>
                        <ColumnDefinition Width="*"/>
                    </Grid.ColumnDefinitions>
                    <TextBlock Name="PhClock" Grid.Column="0" Text="02:42" Foreground="#F3ECFC" FontSize="11.5" FontWeight="SemiBold" VerticalAlignment="Center"/>
                    <Border Grid.Column="1" Width="76" Height="19" CornerRadius="9.5" Background="#06040A" VerticalAlignment="Center">
                        <Ellipse Width="6" Height="6" Fill="#1A1526" HorizontalAlignment="Right" Margin="0,0,8,0"/>
                    </Border>
                    <StackPanel Grid.Column="2" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Center">
                        <!-- Barras de señal + batería minimalistas -->
                        <Rectangle Width="2.5" Height="5" Fill="#D8CCE8" RadiusX="1" RadiusY="1" VerticalAlignment="Bottom" Margin="0,0,1.5,1"/>
                        <Rectangle Width="2.5" Height="7.5" Fill="#D8CCE8" RadiusX="1" RadiusY="1" VerticalAlignment="Bottom" Margin="0,0,1.5,1"/>
                        <Rectangle Width="2.5" Height="10" Fill="#FFFFFF" RadiusX="1" RadiusY="1" VerticalAlignment="Bottom" Margin="0,0,6,1"/>
                        <Border Width="20" Height="10" CornerRadius="2.5" BorderBrush="#D8CCE8" BorderThickness="1" Padding="1.5">
                            <Border Background="#4ADE80" CornerRadius="1"/>
                        </Border>
                    </StackPanel>
                </Grid>

                <!-- 2. Selector interactivo de Port (VODKA ↔ LARP) + insignia [F2] -->
                <Grid Grid.Row="1" Margin="2,0,2,8">
                    <Button Name="PhBtnPort" HorizontalAlignment="Left" Height="23" Padding="8,0" Background="#221738" Foreground="#E9DFF9"
                            BorderBrush="#4B3470" BorderThickness="1" FontSize="11" FontWeight="SemiBold" Cursor="Hand" MaxWidth="225">
                        <Button.Template>
                            <ControlTemplate TargetType="Button">
                                <Border x:Name="bd" Background="{TemplateBinding Background}" BorderBrush="{TemplateBinding BorderBrush}" BorderThickness="1" CornerRadius="6" Padding="{TemplateBinding Padding}">
                                    <ContentPresenter VerticalAlignment="Center" HorizontalAlignment="Left"/>
                                </Border>
                                <ControlTemplate.Triggers>
                                    <Trigger Property="IsMouseOver" Value="True">
                                        <Setter TargetName="bd" Property="Background" Value="#362457"/>
                                        <Setter TargetName="bd" Property="BorderBrush" Value="#FF4B8E"/>
                                    </Trigger>
                                </ControlTemplate.Triggers>
                            </ControlTemplate>
                        </Button.Template>
                        <TextBlock Name="PhPortName" Text="⇄  VODKA v0.7.7" TextTrimming="CharacterEllipsis"/>
                    </Button>
                    <Border HorizontalAlignment="Right" Background="#221738" BorderBrush="#453068" BorderThickness="1" CornerRadius="6" Padding="7,1.5" VerticalAlignment="Center">
                        <TextBlock Text="[F2]" Foreground="#D8C7EE" FontSize="10.5" FontWeight="Bold"/>
                    </Border>
                </Grid>

                <!-- 3. Mini Tarjeta Hero Vice City -->
                <Border Grid.Row="2" Height="110" CornerRadius="14" BorderBrush="{StaticResource PhoneHeroBorder}" BorderThickness="1.3" Margin="0,0,0,10" Background="#1D1230">
                    <Border Name="PhHeroBg" CornerRadius="13" Background="#1D1230">
                        <Border CornerRadius="13" Padding="12,10">
                            <Border.Background>
                                <LinearGradientBrush StartPoint="0.5,0" EndPoint="0.5,1">
                                    <GradientStop Color="#22120B1F" Offset="0"/>
                                    <GradientStop Color="#88120B1F" Offset="0.52"/>
                                    <GradientStop Color="#F0130C21" Offset="1"/>
                                </LinearGradientBrush>
                            </Border.Background>
                            <StackPanel VerticalAlignment="Bottom">
                                <Border HorizontalAlignment="Left" Background="#CC441A39" BorderBrush="#FF7A9C" BorderThickness="1" CornerRadius="5" Padding="7,1.5" Margin="0,0,0,4">
                                    <TextBlock Name="PhBadge" Text="ACTUAL · #001" Foreground="#FFD1C2" FontSize="10" FontWeight="Bold"/>
                                </Border>
                                <TextBlock Name="PhActiveMission" Text="..." Foreground="#FFFFFF" FontSize="18" FontWeight="ExtraBold" TextTrimming="CharacterEllipsis"/>
                            </StackPanel>
                        </Border>
                    </Border>
                </Border>

                <!-- 4. Título de sección -->
                <Grid Grid.Row="3" Margin="2,0,2,8">
                    <TextBlock Name="PhSectionTitle" Text="MIS MISIONES" Foreground="#BBA9D6" FontSize="11" FontWeight="Bold" VerticalAlignment="Center"/>
                    <TextBlock Name="PhCountLabel" Text="0" Foreground="#8C79AD" FontSize="11" FontWeight="SemiBold" HorizontalAlignment="Right" VerticalAlignment="Center"/>
                </Grid>

                <!-- 5. Lista de 6 misiones paginadas (sin scroll) -->
                <StackPanel Name="PhListPanel" Grid.Row="4" VerticalAlignment="Top"/>

                <!-- 6. Paginación ◀ 1 / 1 ▶ -->
                <StackPanel Grid.Row="5" Orientation="Horizontal" HorizontalAlignment="Center" Margin="0,4,0,10">
                    <Button Name="PhBtnPrev" Content="◀" Style="{StaticResource PhoneNavBtn}" Margin="0,0,12,0"/>
                    <TextBlock Name="PhPageLabel" Text="1 / 1" Foreground="#DFD4F2" FontSize="12" FontWeight="SemiBold" VerticalAlignment="Center" MinWidth="42" TextAlignment="Center"/>
                    <Button Name="PhBtnNext" Content="▶" Style="{StaticResource PhoneNavBtn}" Margin="12,0,0,0"/>
                </StackPanel>

                <!-- 7. Estado / progreso al cargar -->
                <TextBlock Name="PhStatusText" Grid.Row="6" Text="" Foreground="#4ADE80" FontSize="11.5" FontWeight="SemiBold"
                           HorizontalAlignment="Center" TextAlignment="Center" TextTrimming="CharacterEllipsis" Margin="0,0,0,6" Visibility="Collapsed"/>

                <!-- 8. Botón principal atardecer -->
                <Button Name="PhBtnLoad" Grid.Row="7" Content="▶   Cargar misión" Style="{StaticResource PhoneLoadBtn}" Margin="0,0,0,6"/>

                <!-- 9. Hint + barra inferior estilo iPhone -->
                <StackPanel Grid.Row="8" HorizontalAlignment="Center">
                    <TextBlock Name="PhHintText" Text="F3 / Esc para cerrar  ·  ↑↓ elegir" Foreground="#8372A3" FontSize="10.5" HorizontalAlignment="Center" Margin="0,0,0,7"/>
                    <Border Width="98" Height="4" CornerRadius="2" Background="#463566" HorizontalAlignment="Center"/>
                </StackPanel>
            </Grid>
        </Border>
    </Border>
</Window>
'@

$PhoneWindow     = [Windows.Markup.XamlReader]::Load((New-Object System.Xml.XmlNodeReader $PhoneXaml))
$PhClock         = $PhoneWindow.FindName('PhClock')
$PhBtnPort       = $PhoneWindow.FindName('PhBtnPort')
$PhPortName      = $PhoneWindow.FindName('PhPortName')
$PhHeroBg        = $PhoneWindow.FindName('PhHeroBg')
$PhBadge         = $PhoneWindow.FindName('PhBadge')
$PhActiveMission = $PhoneWindow.FindName('PhActiveMission')
$PhSectionTitle  = $PhoneWindow.FindName('PhSectionTitle')
$PhCountLabel    = $PhoneWindow.FindName('PhCountLabel')
$PhListPanel     = $PhoneWindow.FindName('PhListPanel')
$PhBtnPrev       = $PhoneWindow.FindName('PhBtnPrev')
$PhPageLabel     = $PhoneWindow.FindName('PhPageLabel')
$PhBtnNext       = $PhoneWindow.FindName('PhBtnNext')
$PhStatusText    = $PhoneWindow.FindName('PhStatusText')
$PhBtnLoad       = $PhoneWindow.FindName('PhBtnLoad')
$PhHintText      = $PhoneWindow.FindName('PhHintText')

# Guardar brush por defecto del banner Vice City para misiones sin miniatura aún
$script:DefaultPhoneBannerBrush = Load-ImageBrushNoLock $BannerPath 1.0
if ($script:DefaultPhoneBannerBrush) { $PhHeroBg.Background = $script:DefaultPhoneBannerBrush }

$script:PhoneHwnd                  = [IntPtr]::Zero
$script:PrevForegroundHwnd         = [IntPtr]::Zero
$script:PhonePageSize              = 6
$script:PhonePage                  = 1
$script:PhoneTotalPages            = 1
$script:PhoneSelectedNumber        = 0
$script:PhoneBusy                  = $false
$script:PhoneLoadStage             = ''
$script:PhoneLoadTarget            = $null
$script:PhoneCloseStarted          = [DateTime]::MinValue
$script:WasGameRunning             = $false
$script:ReopenOverlaysOnGameStart  = $false

$PhoneWindow.Add_SourceInitialized({
    $script:PhoneHwnd = (New-Object System.Windows.Interop.WindowInteropHelper($PhoneWindow)).Handle
    [SaveMgrOverlayNative]::MakeToolWindowInteractive($script:PhoneHwnd)
})

# Permitir arrastrar el Smartphone con el mouse a cualquier punto de la pantalla y recordar su posición
$PhoneWindow.Add_MouseLeftButtonDown({
    param($sender, $e)
    if ($e.ButtonState -eq [System.Windows.Input.MouseButtonState]::Pressed) {
        try {
            $PhoneWindow.DragMove()
            $script:Config.PhoneLeft = [math]::Round($PhoneWindow.Left, 1)
            $script:Config.PhoneTop  = [math]::Round($PhoneWindow.Top, 1)
            Save-AppConfig $script:Config
            if ($OverlayWindow.IsVisible) { Position-OverlayHud }
        } catch { }
    }
})

function Position-PhoneOverlay {
    $sw = [System.Windows.SystemParameters]::PrimaryScreenWidth
    $sh = [System.Windows.SystemParameters]::PrimaryScreenHeight
    $maxL = [Math]::Max(16, $sw - $PhoneWindow.Width - 8)
    $maxT = [Math]::Max(16, $sh - $PhoneWindow.Height - 8)
    if ($script:Config.PhoneLeft -ge 0 -and $script:Config.PhoneTop -ge 0) {
        $PhoneWindow.Left = [Math]::Min($maxL, [Math]::Max(8, [double]$script:Config.PhoneLeft))
        $PhoneWindow.Top  = [Math]::Min($maxT, [Math]::Max(8, [double]$script:Config.PhoneTop))
    } else {
        $PhoneWindow.Left = [Math]::Max(16, $sw - $PhoneWindow.Width - 26)
        $PhoneWindow.Top  = [Math]::Max(16, $sh - $PhoneWindow.Height - 44)
    }
}

function Render-PhoneOverlay {
    $conv = New-Object System.Windows.Media.BrushConverter
    $PhClock.Text        = (Get-Date).ToString('HH:mm')
    $port = Get-CurrentPort
    $portPrefix = if ($script:AvailablePorts.Count -gt 1) { '⇄  ' } else { '' }
    $PhPortName.Text     = if ($port) { "$portPrefix$($port.Name)" } else { 'GTA VI' }
    $PhBtnPort.ToolTip   = T 'PhonePortTip'
    $PhSectionTitle.Text = T 'CampaignTitle'
    $PhBtnLoad.Content   = T 'PhoneBtnLoad'
    $PhHintText.Text     = T 'PhoneHint'

    $items = @($script:AllArchived | Sort-Object Number)
    $curNum = Get-ActiveCursor ''
    $activeItem = $items | Where-Object { $_.Number -eq $curNum } | Select-Object -First 1

    $PhCountLabel.Text = if ($items.Count -eq 1) { T 'CountSingular' } else { TF 'CountPluralFmt' @($items.Count) }
    $script:PhoneTotalPages = [Math]::Max(1, [int][Math]::Ceiling($items.Count / [double]$script:PhonePageSize))
    if ($script:PhonePage -lt 1) { $script:PhonePage = 1 }
    if ($script:PhonePage -gt $script:PhoneTotalPages) { $script:PhonePage = $script:PhoneTotalPages }

    if ($script:PhoneSelectedNumber -le 0 -and $items.Count -gt 0) {
        $script:PhoneSelectedNumber = if ($activeItem) { $activeItem.Number } else { $items[0].Number }
    }

    # Actualizar título e insignia de la tarjeta superior del Smartphone (siempre con banner Vice City)
    $previewItem = $items | Where-Object { $_.Number -eq $script:PhoneSelectedNumber } | Select-Object -First 1
    if (-not $previewItem) { $previewItem = $activeItem }

    if ($previewItem) {
        if ($previewItem.Number -eq $curNum -and $curNum -gt 0) {
            $PhBadge.Text = TF 'PhoneBadgeFmt' @($previewItem.Number)
        } else {
            $PhBadge.Text = TF 'PhoneBadgeSelFmt' @($previewItem.Number)
        }
        $PhActiveMission.Text = Format-DisplayMissionName $previewItem.MissionName
    } elseif ($script:LastActiveInfo -and $script:LastActiveInfo.HasSave) {
        $PhBadge.Text         = T 'PhoneBadgeNew'
        $PhActiveMission.Text = Format-DisplayMissionName $script:LastActiveInfo.MissionName
    } else {
        $PhBadge.Text         = T 'PhoneBadgeNew'
        $PhActiveMission.Text = T 'EmptySaveTitle'
    }
    if ($script:DefaultPhoneBannerBrush) { $PhHeroBg.Background = $script:DefaultPhoneBannerBrush }

    $PhListPanel.Children.Clear()
    if ($items.Count -eq 0) {
        $tb = New-Object System.Windows.Controls.TextBlock
        $tb.Text = T 'PhoneEmpty'
        $tb.Foreground = $conv.ConvertFromString('#9A88B8')
        $tb.FontSize = 12
        $tb.HorizontalAlignment = 'Center'
        $tb.Margin = New-Object System.Windows.Thickness(0, 32, 0, 0)
        [void]$PhListPanel.Children.Add($tb)
    } else {
        $startIdx = ($script:PhonePage - 1) * $script:PhonePageSize
        $pageItems = @($items | Select-Object -Skip $startIdx -First $script:PhonePageSize)
        foreach ($it in $pageItems) {
            $isSelected = ($it.Number -eq $script:PhoneSelectedNumber)
            $isActive   = ($it.Number -eq $curNum -and $curNum -gt 0)

            $card = New-Object System.Windows.Controls.Border
            $card.Height = 42
            $card.CornerRadius = New-Object System.Windows.CornerRadius(10)
            $card.Margin = New-Object System.Windows.Thickness(0, 0, 0, 7)
            $card.Padding = New-Object System.Windows.Thickness(12, 0, 12, 0)
            $card.BorderThickness = New-Object System.Windows.Thickness(1)
            $card.Cursor = [System.Windows.Input.Cursors]::Hand
            $card.Tag = $it.Number

            if ($isSelected) {
                $selGrad = New-Object System.Windows.Media.LinearGradientBrush
                $selGrad.StartPoint = New-Object System.Windows.Point(0, 0.5)
                $selGrad.EndPoint   = New-Object System.Windows.Point(1, 0.5)
                $selGrad.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.ColorConverter]::ConvertFromString('#D12889'), 0)))
                $selGrad.GradientStops.Add((New-Object System.Windows.Media.GradientStop([System.Windows.Media.ColorConverter]::ConvertFromString('#982075'), 1)))
                $card.Background  = $selGrad
                $card.BorderBrush = $conv.ConvertFromString('#FF7AC2')
            } elseif ($isActive) {
                $card.Background  = $conv.ConvertFromString('#361737')
                $card.BorderBrush = $conv.ConvertFromString('#9E3274')
            } else {
                $card.Background  = $conv.ConvertFromString('#211738')
                $card.BorderBrush = $conv.ConvertFromString('#37265A')
            }

            $rowGrid = New-Object System.Windows.Controls.Grid
            $c0 = New-Object System.Windows.Controls.ColumnDefinition; $c0.Width = [System.Windows.GridLength]::Auto
            $c1 = New-Object System.Windows.Controls.ColumnDefinition; $c1.Width = New-Object System.Windows.GridLength(1, [System.Windows.GridUnitType]::Star)
            $c2 = New-Object System.Windows.Controls.ColumnDefinition; $c2.Width = [System.Windows.GridLength]::Auto
            [void]$rowGrid.ColumnDefinitions.Add($c0)
            [void]$rowGrid.ColumnDefinitions.Add($c1)
            [void]$rowGrid.ColumnDefinitions.Add($c2)

            $numPrefix = if ($isActive) { "★ $($it.NumLabel)" } else { $it.NumLabel }
            $tNum = New-Object System.Windows.Controls.TextBlock
            $tNum.Text = $numPrefix
            $tNum.Foreground = if ($isSelected) { $conv.ConvertFromString('#FFFFFF') } elseif ($isActive) { $conv.ConvertFromString('#FF9AC8') } else { $conv.ConvertFromString('#A794C4') }
            $tNum.FontSize = 12
            $tNum.FontWeight = 'Bold'
            $tNum.VerticalAlignment = 'Center'
            $tNum.Margin = New-Object System.Windows.Thickness(0, 0, 10, 0)
            [System.Windows.Controls.Grid]::SetColumn($tNum, 0)

            $tName = New-Object System.Windows.Controls.TextBlock
            $tName.Text = Format-DisplayMissionName $it.MissionName
            $tName.Foreground = if ($isSelected -or $isActive) { $conv.ConvertFromString('#FFFFFF') } elseif ($it.Pinned) { $conv.ConvertFromString('#FDE68A') } else { $conv.ConvertFromString('#EFE8FA') }
            $tName.FontSize = 13
            $tName.FontWeight = if ($isSelected -or $isActive -or $it.Pinned) { 'SemiBold' } else { 'Normal' }
            $tName.VerticalAlignment = 'Center'
            $tName.TextTrimming = 'CharacterEllipsis'
            [System.Windows.Controls.Grid]::SetColumn($tName, 1)

            [void]$rowGrid.Children.Add($tNum)
            [void]$rowGrid.Children.Add($tName)
            if ($it.Pinned) {
                $tPin = New-Object System.Windows.Controls.TextBlock
                $tPin.Text = '📌'
                $tPin.Foreground = $conv.ConvertFromString('#F5C451')
                $tPin.FontSize = 12
                $tPin.VerticalAlignment = 'Center'
                $tPin.Margin = New-Object System.Windows.Thickness(6, 0, 0, 0)
                [System.Windows.Controls.Grid]::SetColumn($tPin, 2)
                [void]$rowGrid.Children.Add($tPin)
            }
            $card.Child = $rowGrid

            $card.Add_MouseLeftButtonDown({
                param($sender, $e)
                $e.Handled = $true
                if ($script:PhoneBusy) { return }
                $script:PhoneSelectedNumber = [int]$sender.Tag
                Render-PhoneOverlay
                if ($e.ClickCount -ge 2) {
                    Start-PhoneMissionLoad
                }
            })

            [void]$PhListPanel.Children.Add($card)
        }
    }

    $PhPageLabel.Text     = "$($script:PhonePage) / $($script:PhoneTotalPages)"
    $PhBtnPrev.IsEnabled  = (-not $script:PhoneBusy) -and ($script:PhonePage -gt 1)
    $PhBtnNext.IsEnabled  = (-not $script:PhoneBusy) -and ($script:PhonePage -lt $script:PhoneTotalPages)
    $PhBtnLoad.IsEnabled  = (-not $script:PhoneBusy) -and ($items.Count -gt 0) -and ($null -ne $port)
}

function Close-PhoneOverlay([bool]$restoreFocus = $true) {
    if ($script:PhoneBusy) { return }
    $PhoneWindow.Hide()
    $PhStatusText.Visibility = 'Collapsed'
    if ($restoreFocus -and $script:PrevForegroundHwnd -ne [IntPtr]::Zero) {
        try { [void][SaveMgrOverlayNative]::SetForegroundWindow($script:PrevForegroundHwnd) } catch { }
    }
}

function Open-PhoneOverlay {
    if ($script:PhoneBusy) { return }
    $script:PrevForegroundHwnd = [SaveMgrOverlayNative]::GetForegroundWindow()
    $script:AllArchived = @(Get-AllArchivedSaves)
    $items = @($script:AllArchived | Sort-Object Number)
    $curNum = Get-ActiveCursor ''
    $script:PhoneSelectedNumber = $curNum
    if ($items.Count -gt 0) {
        $idx = -1
        for ($i = 0; $i -lt $items.Count; $i++) {
            if ($items[$i].Number -eq $curNum) { $idx = $i; break }
        }
        if ($idx -ge 0) {
            $script:PhonePage = [int][Math]::Floor($idx / $script:PhonePageSize) + 1
        } else {
            $script:PhonePage = 1
            $script:PhoneSelectedNumber = $items[0].Number
        }
    }
    $PhStatusText.Visibility = 'Collapsed'
    Position-PhoneOverlay
    Render-PhoneOverlay
    $PhoneWindow.Show()
    $PhoneWindow.Topmost = $true
    $null = $PhoneWindow.Activate()
    $null = $PhoneWindow.Focus()
}

function Cycle-PhonePort {
    if ($script:PhoneBusy) { return }
    if ($script:AvailablePorts.Count -le 1) { return }
    $nextIdx = ($CmbPort.SelectedIndex + 1) % $script:AvailablePorts.Count
    $CmbPort.SelectedIndex = $nextIdx
    Render-PhoneOverlay
    Update-OverlayHudContent
}

$PhBtnPort.Add_Click({ Cycle-PhonePort })

function Toggle-BothOverlays {
    if ($script:PhoneBusy) { return }
    if ($PhoneWindow.IsVisible -or $script:OverlayPinned) {
        $OverlayToastTimer.Stop()
        $script:OverlayPinned = $false
        $script:OverlayToastText = ''
        $OverlayWindow.Hide()
        $BtnToggleOverlay.Content = T 'BtnHud'
        Close-PhoneOverlay $true
        Set-Footer (T 'FooterHudOff') '#9E8CB8'
    } else {
        $OverlayToastTimer.Stop()
        $script:OverlayPinned = $true
        Show-OverlayHud
        $BtnToggleOverlay.Content = T 'BtnHudOn'
        Open-PhoneOverlay
        Set-Footer (T 'FooterHudOn') '#D4B8F5'
    }
}

# Sondeo ligero XInput (65 ms) para control de Xbox:
# - LB + D-Pad Abajo (0x0102): abre/cierra juntos HUD + Smartphone
# - Cuando el Smartphone está visible: D-Pad navega, A carga misión, B cierra overlays
$script:PrevPadButtons    = [uint16]0
$script:PadComboLockUntil = [DateTime]::MinValue
$script:PadNavIgnoreUntil = [DateTime]::MinValue

$GamepadTimer = New-Object System.Windows.Threading.DispatcherTimer
$GamepadTimer.Interval = [TimeSpan]::FromMilliseconds(65)
$GamepadTimer.Add_Tick({
    try {
        $btn = [SaveMgrOverlayNative]::GetActiveGamepadButtons()
        $pressed = [uint16](([int]$btn) -band ((-bnot ([int]$script:PrevPadButtons)) -band 0xFFFF))
        $now = Get-Date

        # Combo global: LB (0x0100) + D-Pad Down (0x0002)
        $comboHeld = (($btn -band 0x0102) -eq 0x0102)
        $comboWasHeld = (($script:PrevPadButtons -band 0x0102) -eq 0x0102)
        if ($comboHeld -and (-not $comboWasHeld) -and ($now -ge $script:PadComboLockUntil)) {
            $script:PadComboLockUntil = $now.AddMilliseconds(450)
            $script:PadNavIgnoreUntil = $now.AddMilliseconds(450)
            $script:PrevPadButtons = $btn
            Toggle-BothOverlays
            return
        }

        if ($PhoneWindow.IsVisible -and (-not $script:PhoneBusy) -and ($pressed -ne 0) -and ($now -ge $script:PadNavIgnoreUntil)) {
            $items = @($script:AllArchived | Sort-Object Number)
            if (($pressed -band 0x0001) -ne 0) {
                if ($items.Count -gt 0) {
                    $idx = 0
                    for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i].Number -eq $script:PhoneSelectedNumber) { $idx = $i; break } }
                    if ($idx -gt 0) {
                        $idx--
                        $script:PhoneSelectedNumber = $items[$idx].Number
                        $script:PhonePage = [int][Math]::Floor($idx / $script:PhonePageSize) + 1
                        Render-PhoneOverlay
                    }
                }
            } elseif (($pressed -band 0x0002) -ne 0) {
                if ($items.Count -gt 0) {
                    $idx = 0
                    for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i].Number -eq $script:PhoneSelectedNumber) { $idx = $i; break } }
                    if ($idx -lt ($items.Count - 1)) {
                        $idx++
                        $script:PhoneSelectedNumber = $items[$idx].Number
                        $script:PhonePage = [int][Math]::Floor($idx / $script:PhonePageSize) + 1
                        Render-PhoneOverlay
                    }
                }
            } elseif (($pressed -band 0x0004) -ne 0) {
                if ($script:PhonePage -gt 1) { $script:PhonePage--; Render-PhoneOverlay }
            } elseif (($pressed -band 0x0008) -ne 0) {
                if ($script:PhonePage -lt $script:PhoneTotalPages) { $script:PhonePage++; Render-PhoneOverlay }
            } elseif (($pressed -band 0x0200) -ne 0) {
                # RB -> Cambiar de Port (VODKA ↔ LARP)
                Cycle-PhonePort
            } elseif (($pressed -band 0x1000) -ne 0) {
                Start-PhoneMissionLoad
            } elseif (($pressed -band 0x2000) -ne 0) {
                Toggle-BothOverlays
            }
        }

        $script:PrevPadButtons = $btn
    } catch { }
})

# Maquina de estados no bloqueante para cargar misión desde el Smartphone F3 (cerrar -> copiar SHA-256 -> relanzar)
$PhoneLoadTimer = New-Object System.Windows.Threading.DispatcherTimer
$PhoneLoadTimer.Interval = [TimeSpan]::FromMilliseconds(250)
$PhoneLoadTimer.Add_Tick({
    $port = Get-CurrentPort
    $conv = New-Object System.Windows.Media.BrushConverter
    switch ($script:PhoneLoadStage) {
        'closing' {
            $procs = @(Get-Process -Name 'vodka','larp' -ErrorAction SilentlyContinue)
            if ($procs.Count -eq 0) {
                $script:PhoneLoadStage = 'settling'
                $script:PhoneCloseStarted = Get-Date
                $PhStatusText.Text = TF 'PhoneStepCopyFmt' @($script:PhoneLoadTarget.NumLabel)
                $PhStatusText.Foreground = $conv.ConvertFromString('#FFB88A')
                return
            }
            $elapsed = ((Get-Date) - $script:PhoneCloseStarted).TotalSeconds
            if ($elapsed -ge 4.0) {
                foreach ($pr in $procs) {
                    try { Stop-Process -Id $pr.Id -Force -ErrorAction SilentlyContinue } catch { }
                }
            }
        }
        'settling' {
            # Pausa breve tras cerrar el juego para que NTFS libere los archivos de guardado
            if (((Get-Date) - $script:PhoneCloseStarted).TotalMilliseconds -ge 500) {
                $script:PhoneLoadStage = 'swapping'
            }
        }
        'swapping' {
            $PhoneLoadTimer.Stop()
            $ok = Promote-SaveToPrincipal $script:PhoneLoadTarget $true
            if (-not $ok) {
                $script:PhoneBusy = $false
                $script:PhoneLoadStage = ''
                $PhStatusText.Text = T 'MsgLoadErr'
                $PhStatusText.Foreground = $conv.ConvertFromString('#FF7E96')
                $Timer.Start()
                Render-PhoneOverlay
                return
            }
            $PhStatusText.Text = TF 'PhoneStepLaunchFmt' @($port.Name)
            $PhStatusText.Foreground = $conv.ConvertFromString('#60A5FA')
            $script:ReopenOverlaysOnGameStart = $true
            Launch-CurrentPort
            $PhStatusText.Text = T 'PhoneDone'
            $PhStatusText.Foreground = $conv.ConvertFromString('#4ADE80')
            $script:PhoneLoadStage = 'done'
            $script:PhoneCloseStarted = Get-Date
            $Timer.Start()
            $PhoneLoadTimer.Start()
        }
        'done' {
            if (((Get-Date) - $script:PhoneCloseStarted).TotalSeconds -ge 1.4) {
                $PhoneLoadTimer.Stop()
                $script:PhoneBusy = $false
                $script:PhoneLoadStage = ''
                $PhoneWindow.Hide()
                $PhStatusText.Visibility = 'Collapsed'
            }
        }
    }
})

function Start-PhoneMissionLoad {
    if ($script:PhoneBusy) { return }
    $port = Get-CurrentPort
    if (-not $port) { return }
    $target = $script:AllArchived | Where-Object { $_.Number -eq $script:PhoneSelectedNumber } | Select-Object -First 1
    if (-not $target) { return }

    $conv = New-Object System.Windows.Media.BrushConverter
    $script:PhoneBusy = $true
    $script:PhoneLoadTarget = $target
    $Timer.Stop()
    Render-PhoneOverlay

    $PhStatusText.Visibility = 'Visible'
    if ($OverlayWindow.IsVisible) {
        $OverlayToastTimer.Stop()
        $OverlayWindow.Hide()
    }
    $procs = @(Get-Process -Name 'vodka','larp' -ErrorAction SilentlyContinue)
    if ($procs.Count -gt 0) {
        $PhStatusText.Text = T 'PhoneStepClose'
        $PhStatusText.Foreground = $conv.ConvertFromString('#FBBF24')
        foreach ($pr in $procs) {
            try { $null = $pr.CloseMainWindow() } catch { }
        }
        $script:PhoneCloseStarted = Get-Date
        $script:PhoneLoadStage = 'closing'
    } else {
        $PhStatusText.Text = TF 'PhoneStepCopyFmt' @($target.NumLabel)
        $PhStatusText.Foreground = $conv.ConvertFromString('#FFB88A')
        $script:PhoneLoadStage = 'swapping'
    }
    $PhoneLoadTimer.Start()
}

$PhBtnPrev.Add_Click({
    if ($script:PhoneBusy) { return }
    if ($script:PhonePage -gt 1) {
        $script:PhonePage--
        Render-PhoneOverlay
    }
})
$PhBtnNext.Add_Click({
    if ($script:PhoneBusy) { return }
    if ($script:PhonePage -lt $script:PhoneTotalPages) {
        $script:PhonePage++
        Render-PhoneOverlay
    }
})
$PhBtnLoad.Add_Click({ Start-PhoneMissionLoad })

$PhoneWindow.Add_PreviewKeyDown({
    param($sender, $e)
    if ($script:PhoneBusy) { $e.Handled = $true; return }
    $items = @($script:AllArchived | Sort-Object Number)
    switch ($e.Key) {
        'Escape' { Toggle-BothOverlays; $e.Handled = $true }
        'F2'     { Toggle-BothOverlays; $e.Handled = $true }
        'Tab'    { Cycle-PhonePort; $e.Handled = $true }
        'Return' { Start-PhoneMissionLoad; $e.Handled = $true }
        'Up' {
            if ($items.Count -gt 0) {
                $idx = 0
                for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i].Number -eq $script:PhoneSelectedNumber) { $idx = $i; break } }
                if ($idx -gt 0) {
                    $idx--
                    $script:PhoneSelectedNumber = $items[$idx].Number
                    $script:PhonePage = [int][Math]::Floor($idx / $script:PhonePageSize) + 1
                    Render-PhoneOverlay
                }
            }
            $e.Handled = $true
        }
        'Down' {
            if ($items.Count -gt 0) {
                $idx = 0
                for ($i = 0; $i -lt $items.Count; $i++) { if ($items[$i].Number -eq $script:PhoneSelectedNumber) { $idx = $i; break } }
                if ($idx -lt ($items.Count - 1)) {
                    $idx++
                    $script:PhoneSelectedNumber = $items[$idx].Number
                    $script:PhonePage = [int][Math]::Floor($idx / $script:PhonePageSize) + 1
                    Render-PhoneOverlay
                }
            }
            $e.Handled = $true
        }
        'Left' {
            if ($script:PhonePage -gt 1) { $script:PhonePage--; Render-PhoneOverlay }
            $e.Handled = $true
        }
        'Right' {
            if ($script:PhonePage -lt $script:PhoneTotalPages) { $script:PhonePage++; Render-PhoneOverlay }
            $e.Handled = $true
        }
    }
})

# Estado en memoria (paginación: 8 filas por bloque, sin scroll vertical)
$script:AllArchived        = @()
$script:PageSize           = 8
$script:CurrentPage        = 1
$script:TotalPages         = 1
$script:LastFingerprint    = ''
$script:PendingFingerprint = ''
$script:PendingSince       = [DateTime]::MinValue
$script:LastActiveInfo     = $null

function Get-CurrentPort {
    if ($script:AvailablePorts.Count -eq 0) { return $null }
    $idx = $CmbPort.SelectedIndex
    if ($idx -lt 0 -or $idx -ge $script:AvailablePorts.Count) { return $script:AvailablePorts[0] }
    return $script:AvailablePorts[$idx]
}

function Set-Footer([string]$msg, [string]$color = '#B3A3CC') {
    $ts = (Get-Date).ToString('HH:mm:ss')
    $TxtFooterLog.Text = "[$ts] $msg"
    $TxtFooterLog.Foreground = (New-Object System.Windows.Media.BrushConverter).ConvertFromString($color)
}

function Update-WatchBadge {
    $conv = New-Object System.Windows.Media.BrushConverter
    $TxtWatchState.Text = T 'WatchLive'
    $TxtWatchState.Foreground = $conv.ConvertFromString('#4ADE80')
    $WatchPill.Background = $conv.ConvertFromString('#122B27')
    $WatchPill.BorderBrush = $conv.ConvertFromString('#236652')
}

# Aplica todos los textos del idioma seleccionado (ES / EN) al vuelo
function Apply-LanguageUI {
    $conv = New-Object System.Windows.Media.BrushConverter
    $isEn = ($script:Config.Language -eq 'en')

    $Window.Title              = T 'AppWindowTitle'
    $TxtWinTitle.Text          = T 'AppWindowTitle'
    $TxtHeaderTitle.Text       = T 'HeaderTitle'
    $TxtHeaderSubtitle.Text    = T 'HeaderSubtitle'
    $BtnAddPort.ToolTip        = T 'BtnAddPortTip'
    $BtnHelp.ToolTip           = T 'BtnHelpTip'
    $BtnCaptureNow.Content     = T 'BtnCapture'
    $BtnStartFresh.Content     = T 'BtnStartFresh'
    $BtnToggleOverlay.Content  = if ($script:OverlayPinned -or $PhoneWindow.IsVisible) { T 'BtnHudOn' } else { T 'BtnHud' }
    $BtnToggleOverlay.ToolTip  = T 'BtnHudTip'
    $CmbOverlayCorner.ToolTip  = T 'CornerTip'
    $BtnRefresh.Content        = T 'BtnRefresh'
    $TxtCampaignTitle.Text     = T 'CampaignTitle'
    $TxtSearch.ToolTip         = T 'SearchTip'
    $BtnPagePrev.Content       = T 'BtnPrev'
    $BtnPageNext.Content       = T 'BtnNext'
    $BtnTogglePin.ToolTip      = T 'BtnPinTip'
    $BtnRename.Content         = T 'BtnRename'
    $BtnOpenFolder.Content     = T 'BtnOpenFolder'
    $BtnDelete.Content         = T 'BtnDelete'
    $BtnOpenArchiveRoot.Content= T 'BtnOpenDb'

    $GridSaves.Columns[0].Header = T 'ColState'
    $GridSaves.Columns[1].Header = T 'ColNum'
    $GridSaves.Columns[2].Header = T 'ColMission'
    $GridSaves.Columns[3].Header = T 'ColType'
    $GridSaves.Columns[4].Header = T 'ColDate'
    $GridSaves.Columns[5].Header = T 'ColPort'
    $GridSaves.Columns[6].Header = T 'ColNote'

    if ($isEn) {
        $BtnLangEn.Background = $conv.ConvertFromString('#6E194D')
        $BtnLangEn.Foreground = $conv.ConvertFromString('#FFFFFF')
        $BtnLangEs.Background = $conv.ConvertFromString('Transparent')
        $BtnLangEs.Foreground = $conv.ConvertFromString('#A794C4')
    } else {
        $BtnLangEs.Background = $conv.ConvertFromString('#6E194D')
        $BtnLangEs.Foreground = $conv.ConvertFromString('#FFFFFF')
        $BtnLangEn.Background = $conv.ConvertFromString('Transparent')
        $BtnLangEn.Foreground = $conv.ConvertFromString('#A794C4')
    }

    Populate-CornerDropdown
    Update-WatchBadge

    foreach ($it in $script:AllArchived) {
        $it.SaveTimeFmt     = Format-DisplayDateString $it.SaveTime
        $it.DisplayMission  = Format-DisplayMissionName $it.MissionName
        $it.DisplaySaveType = Format-DisplaySaveType $it.SaveType
        $it.DisplayNote     = Format-DisplayNote $it.Note
    }
    $null = Refresh-ActiveCard
    Apply-GridFilter $false
    Update-OverlayHudContent
    if ($PhoneWindow.IsVisible) { Render-PhoneOverlay }
}

function Sync-ActiveCursorWithDisk($port, $info) {
    $curNum = Get-ActiveCursor ''
    $exists = $script:AllArchived | Where-Object { $_.Number -eq $curNum } | Select-Object -First 1
    if ($curNum -gt 0 -and $exists) { return $curNum }

    if ($info -and $info.HasSave -and $info.Sha256) {
        $match = $script:AllArchived | Where-Object { $_.Sha256 -eq $info.Sha256 } | Sort-Object Number | Select-Object -First 1
        if ($match) {
            Set-ActiveCursor '' $match.Number
            return $match.Number
        }
    }
    if ($script:AllArchived.Count -gt 0) {
        $last = $script:AllArchived | Sort-Object Number -Descending | Select-Object -First 1
        Set-ActiveCursor '' $last.Number
        return $last.Number
    }
    return 0
}

function Refresh-ActiveCard {
    $port = Get-CurrentPort
    $conv = New-Object System.Windows.Media.BrushConverter

    if (-not $port) {
        $TxtPrincipalBadge.Text = T 'BadgeNew'
        $TxtGameRunState.Text   = ''
        $TxtActiveMission.Text  = T 'EmptySaveTitle'
        $TxtActiveDetails.Text  = T 'MsgNoPortSetup'
        $TxtNextAction.Text     = ''
        $BtnPlay.IsEnabled      = $false
        $BtnPlay.Content        = T 'BtnPlay'
        return $null
    }

    $running = Is-PortGameRunning $port
    $info = Inspect-SaveFolder $port.Saves
    $script:LastActiveInfo = $info

    $curNum = Sync-ActiveCursorWithDisk $port $info
    $principalItem = $script:AllArchived | Where-Object { $_.Number -eq $curNum } | Select-Object -First 1
    $needsSync = ($null -ne $principalItem) -and ($info.Sha256 -ne $principalItem.Sha256)

    if ($running) {
        $TxtGameRunState.Text = TF 'GameRunningFmt' @("$($port.Exe).exe")
        $TxtGameRunState.Foreground = $conv.ConvertFromString('#FBBF24')
        $BtnPlay.IsEnabled = $false
        $BtnPlay.Content = T 'BtnPlaying'
    } elseif ($needsSync) {
        $TxtGameRunState.Text = TF 'GameNeedsSyncFmt' @($principalItem.NumLabel, $port.Name)
        $TxtGameRunState.Foreground = $conv.ConvertFromString('#60A5FA')
        $BtnPlay.IsEnabled = $true
        $BtnPlay.Content = T 'BtnSyncPlay'
    } else {
        $TxtGameRunState.Text = T 'GameClosed'
        $TxtGameRunState.Foreground = $conv.ConvertFromString('#4ADE80')
        $BtnPlay.IsEnabled = $true
        $BtnPlay.Content = T 'BtnPlay'
    }

    $nextNum = Get-NextUnlockedSlotNumber ($curNum + 1) $script:AllArchived
    $nextExisting = $script:AllArchived | Where-Object { $_.Number -eq $nextNum } | Select-Object -First 1
    $laterCount = @($script:AllArchived | Where-Object { $_.Number -gt $nextNum }).Count

    if ($principalItem) {
        $TxtPrincipalBadge.Text = TF 'BadgePrincipalFmt' @($curNum)
        $TxtActiveMission.Text  = Format-DisplayMissionName $principalItem.MissionName
        $TxtActiveDetails.Text  = "$(Format-DisplaySaveType $principalItem.SaveType)  ·  $($principalItem.Slot)  ·  $($principalItem.SaveTimeFmt)"
    } elseif ($info.HasSave) {
        $TxtPrincipalBadge.Text = T 'BadgeNew'
        $TxtActiveMission.Text  = Format-DisplayMissionName $info.MissionName
        $dtStr = Format-DisplayDate $info.LastWrite
        $TxtActiveDetails.Text  = "$(Format-DisplaySaveType $info.SaveType)  ·  $($info.Slot)  ·  $dtStr"
    } else {
        $TxtPrincipalBadge.Text = T 'BadgeNew'
        $TxtActiveMission.Text  = Format-DisplayMissionName $info.MissionName
        $TxtActiveDetails.Text  = if ($info.FileCount -eq 0) { T 'EmptySaveHint' } else { TF 'ProfileOnlyHint' @($info.FileCount) }
    }

    if ($nextExisting) {
        $extra = if ($laterCount -gt 0) { TF 'NextReplaceExtra' @($laterCount) } else { '' }
        $TxtNextAction.Text = TF 'NextReplaceFmt' @($nextNum, (Format-DisplayMissionName $nextExisting.MissionName), $extra)
        $TxtNextAction.Foreground = $conv.ConvertFromString('#FFB88A')
    } else {
        $TxtNextAction.Text = TF 'NextCreateFmt' @($nextNum)
        $TxtNextAction.Foreground = $conv.ConvertFromString('#D4B8F5')
    }

    if ($OverlayWindow.IsVisible) { Update-OverlayHudContent }
    return $info
}

function Apply-GridFilter([bool]$jumpToPrincipal = $false) {
    $curNum = Get-ActiveCursor ''
    $nextNum = Get-NextUnlockedSlotNumber ($curNum + 1) $script:AllArchived

    foreach ($it in $script:AllArchived) {
        if ($it.Number -eq $curNum -and $curNum -gt 0) {
            $it.StateLabel = if ($it.Pinned) { T 'StatePrincipalPin' } else { T 'StatePrincipal' }
            $it.RowState   = 'principal'
        } elseif ($it.Pinned) {
            $it.StateLabel = T 'StatePinned'
            $it.RowState   = 'pinned'
        } elseif ($it.Number -eq $nextNum) {
            $it.StateLabel = T 'StateNext'
            $it.RowState   = 'next'
        } elseif ($curNum -gt 0 -and $it.Number -gt $nextNum) {
            $it.StateLabel = T 'StateFuture'
            $it.RowState   = 'future'
        } else {
            $it.StateLabel = T 'StatePast'
            $it.RowState   = 'past'
        }
    }

    $q = $TxtSearch.Text.Trim()
    $items = @($script:AllArchived | Sort-Object Number)
    if ($q) {
        $items = @($items | Where-Object {
            $_.MissionName -ilike "*$q*" -or $_.DisplayMission -ilike "*$q*" -or $_.Note -ilike "*$q*" -or $_.DisplayNote -ilike "*$q*" -or $_.PortName -ilike "*$q*" -or $_.SaveType -ilike "*$q*" -or $_.DisplaySaveType -ilike "*$q*" -or $_.NumLabel -ilike "*$q*"
        })
    }

    $totalFiltered = $items.Count
    $script:TotalPages = [Math]::Max(1, [int][Math]::Ceiling($totalFiltered / [double]$script:PageSize))

    if ($jumpToPrincipal -and $totalFiltered -gt 0) {
        $pIdx = -1
        for ($i = 0; $i -lt $totalFiltered; $i++) {
            if ($items[$i].RowState -eq 'principal') { $pIdx = $i; break }
        }
        if ($pIdx -ge 0) {
            $script:CurrentPage = [int][Math]::Floor($pIdx / $script:PageSize) + 1
        }
    }

    if ($script:CurrentPage -lt 1) { $script:CurrentPage = 1 }
    if ($script:CurrentPage -gt $script:TotalPages) { $script:CurrentPage = $script:TotalPages }

    $startIdx = ($script:CurrentPage - 1) * $script:PageSize
    $pageItems = @($items | Select-Object -Skip $startIdx -First $script:PageSize)

    $GridSaves.ItemsSource = $null
    $GridSaves.ItemsSource = $pageItems

    $cnt = $script:AllArchived.Count
    $TxtCounts.Text = if ($cnt -eq 1) { T 'CountSingular' } else { TF 'CountPluralFmt' @($cnt) }

    if ($totalFiltered -eq 0) {
        $TxtPageRange.Text = T 'PageEmpty'
    } else {
        $fromNum = $startIdx + 1
        $toNum   = $startIdx + $pageItems.Count
        $TxtPageRange.Text = TF 'PageRangeFmt' @($fromNum, $toNum, $totalFiltered)
    }
    $TxtPageInfo.Text      = TF 'PageInfoFmt' @($script:CurrentPage, $script:TotalPages)
    $BtnPagePrev.IsEnabled = ($script:CurrentPage -gt 1)
    $BtnPageNext.IsEnabled = ($script:CurrentPage -lt $script:TotalPages)

    Update-SelectedButtonLabel
}

function Refresh-ArchiveList([bool]$jumpToPrincipal = $false) {
    $script:AllArchived = @(Get-AllArchivedSaves)
    Apply-GridFilter $jumpToPrincipal
}

function Update-SelectedButtonLabel {
    $sel = $GridSaves.SelectedItem
    if ($sel) {
        $dispM = Format-DisplayMissionName $sel.MissionName
        $shortName = if ($dispM.Length -gt 22) { $dispM.Substring(0, 22) + '...' } else { $dispM }
        $BtnSetPrincipal.Content = TF 'BtnSetPrincipalFmt' @($sel.NumLabel, $shortName)
        $BtnTogglePin.Content = if ($sel.Pinned) { T 'BtnUnpin' } else { T 'BtnPin' }
    } else {
        $BtnSetPrincipal.Content = T 'BtnSetPrincipal'
        $BtnTogglePin.Content = T 'BtnPin'
    }
}

$script:IsSwapping = $false

function Promote-SaveToPrincipal($sel, [bool]$skipConfirm = $false) {
    if ($script:IsSwapping) { return $false }
    if (-not $sel) {
        [System.Windows.MessageBox]::Show((T 'MsgSelectFirst'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return $false
    }
    $port = Get-CurrentPort
    if (-not $port) {
        [System.Windows.MessageBox]::Show((T 'MsgNoPortSetup'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return $false
    }
    if (Is-PortGameRunning $port) {
        [System.Windows.MessageBox]::Show((TF 'MsgCloseGameFirst' @("$($port.Exe).exe")), (T 'AppWindowTitle'), 'OK', 'Warning') | Out-Null
        return $false
    }

    $nextNum = $sel.Number + 1
    if (-not $skipConfirm) {
        $laterSaves = @($script:AllArchived | Where-Object { $_.Number -gt $sel.Number })
        $body = if ($laterSaves.Count -gt 0) {
            TF 'MsgPromoteLater' @($sel.NumLabel, $sel.MissionName, $port.Name, $laterSaves.Count)
        } else {
            TF 'MsgPromoteEnd' @($sel.NumLabel, $sel.MissionName, $port.Name, $nextNum)
        }
        $ans = [System.Windows.MessageBox]::Show($body, (T 'MsgPromoteTitle'), 'YesNo', 'Question')
        if ($ans -ne 'Yes') { return $false }
    }

    $script:IsSwapping = $true
    try {
        $curInfo = Inspect-SaveFolder $port.Saves
        if ($curInfo.HasSave) {
            $safeTag = Get-SafeFolderName $curInfo.MissionName 32
            $uniqId  = (Get-Date).ToString('yyyyMMdd-HHmmss-fff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 4)
            $safeDst = Join-Path $SafetyRoot ("antes-cambiar-$uniqId-$safeTag\saves")
            if (-not (Copy-FolderVerified $port.Saves $safeDst)) {
                [System.Windows.MessageBox]::Show((T 'MsgSafetyErr'), (T 'AppWindowTitle'), 'OK', 'Error') | Out-Null
                return $false
            }
        }

        if (-not (Copy-FolderVerified $sel.SavesPath $port.Saves)) {
            [System.Windows.MessageBox]::Show((T 'MsgLoadErr'), (T 'AppWindowTitle'), 'OK', 'Error') | Out-Null
            return $false
        }

        Set-ActiveCursor '' $sel.Number

        $newInfo = Refresh-ActiveCard
        $script:LastFingerprint = $newInfo.Fingerprint
        $script:PendingFingerprint = ''
        Apply-GridFilter $false
        Set-Footer (TF 'FooterLoadedFmt' @($sel.NumLabel, $sel.MissionName)) '#4ADE80'
        return $true
    } catch {
        $errMsg = $_.Exception.Message
        Add-Content -LiteralPath (Join-Path $AppRoot 'app.log') -Value ("[" + (Get-Date).ToString('yyyy-MM-dd HH:mm:ss') + "] Promote-SaveToPrincipal ERROR: " + $errMsg) -Encoding UTF8
        [System.Windows.MessageBox]::Show((T 'MsgLoadErr') + "`n`n$errMsg", (T 'AppWindowTitle'), 'OK', 'Error') | Out-Null
        return $false
    } finally {
        $script:IsSwapping = $false
    }
}

function Set-SelectedAsPrincipal {
    $null = Promote-SaveToPrincipal $GridSaves.SelectedItem $false
}

function Launch-CurrentPort {
    $port = Get-CurrentPort
    if (-not $port) {
        [System.Windows.MessageBox]::Show((T 'MsgNoPortSetup'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return
    }
    if (Is-PortGameRunning $port) {
        [System.Windows.MessageBox]::Show((TF 'MsgAlreadyRunning' @($port.Name)), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return
    }
    if (-not (Test-Path -LiteralPath $port.Launcher -PathType Leaf)) {
        [System.Windows.MessageBox]::Show((TF 'MsgNoLauncher' @($port.Launcher)), (T 'AppWindowTitle'), 'OK', 'Error') | Out-Null
        return
    }
    try {
        if ($port.Launcher.EndsWith('.ps1', [StringComparison]::OrdinalIgnoreCase)) {
            Start-Process -FilePath 'powershell.exe' -ArgumentList @('-NoProfile','-ExecutionPolicy','Bypass','-WindowStyle','Minimized','-File',$port.Launcher) -WorkingDirectory $port.Root
        } else {
            Start-Process -FilePath $port.Launcher -WorkingDirectory $port.Root
        }
        $curNum = Get-ActiveCursor ''
        $tag = if ($curNum -gt 0) { TF 'FromNumFmt' @($curNum) } else { T 'FromNewTag' }
        Set-Footer (TF 'FooterLaunchingFmt' @($port.Name, $tag)) '#4ADE80'
        $null = Refresh-ActiveCard
    } catch {
        [System.Windows.MessageBox]::Show((TF 'MsgLaunchErr' @($_.Exception.Message)), (T 'AppWindowTitle'), 'OK', 'Error') | Out-Null
    }
}

# --- Eventos ---
$BtnLangEs.Add_Click({
    if ($script:Config.Language -ne 'es') {
        $script:Config.Language = 'es'
        Save-AppConfig $script:Config
        Apply-LanguageUI
        Set-Footer (T 'FooterLangChanged') '#D4B8F5'
    }
})

$BtnLangEn.Add_Click({
    if ($script:Config.Language -ne 'en') {
        $script:Config.Language = 'en'
        Save-AppConfig $script:Config
        Apply-LanguageUI
        Set-Footer (T 'FooterLangChanged') '#D4B8F5'
    }
})

$BtnHelp.Add_Click({
    if (-not (Test-Path -LiteralPath $GuidePath -PathType Leaf)) {
        [System.Windows.MessageBox]::Show((T 'MsgGuideMissing'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return
    }
    try {
        $langTag = if ($script:Config.Language -eq 'en') { 'en' } else { 'es' }
        $langJs = Join-Path $AssetsRoot 'guide-lang.js'
        Set-Content -LiteralPath $langJs -Value "window.GTA6_SM_APP_LANG='$langTag';" -Encoding UTF8 -ErrorAction SilentlyContinue
        Start-Process -FilePath $GuidePath
        Set-Footer (T 'FooterGuideOpened') '#D4B8F5'
    } catch { }
})

$CmbPort.Add_SelectionChanged({
    if ($script:SuppressUiEvents) { return }
    $p = Get-CurrentPort
    if (-not $p) { return }
    $script:Config.SelectedPortId = $p.Id
    Save-AppConfig $script:Config
    $script:LastFingerprint = ''
    $script:PendingFingerprint = ''
    $info = Refresh-ActiveCard
    if ($info) { $script:LastFingerprint = $info.Fingerprint }
    # Si es la primera vez (lista vacía) y este port ya tiene partida, capturarla automáticamente como #001
    if ($script:AllArchived.Count -eq 0 -and $info -and $info.HasSave -and $script:Config.AutoWatch) {
        $initRes = Record-GameplaySave $p $info (T 'InitNote')
        if ($initRes.Status -eq 'saved') {
            $script:AllArchived = @(Get-AllArchivedSaves)
            $null = Refresh-ActiveCard
            Apply-GridFilter $true
            Set-Footer $initRes.Message '#4ADE80'
            return
        }
    }
    Apply-GridFilter $false
    Set-Footer (TF 'FooterPortChanged' @($p.Name)) '#D4B8F5'
})

$BtnAddPort.Add_Click({
    $fb = New-Object System.Windows.Forms.FolderBrowserDialog
    $fb.Description = T 'MsgPortPicker'
    $fb.ShowNewFolderButton = $false
    if ($fb.ShowDialog() -ne [System.Windows.Forms.DialogResult]::OK) { return }
    $picked = $fb.SelectedPath.TrimEnd('\')
    $entry = Build-PortEntryFromRoot $picked
    if (-not $entry) {
        [System.Windows.MessageBox]::Show((T 'MsgPortNotFound'), (T 'AppWindowTitle'), 'OK', 'Warning') | Out-Null
        return
    }
    $already = $script:AvailablePorts | Where-Object { $_.Root.TrimEnd('\') -ieq $picked } | Select-Object -First 1
    if ($already) {
        [System.Windows.MessageBox]::Show((T 'MsgPortExists'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return
    }
    $script:Config.CustomPortRoots = @($script:Config.CustomPortRoots) + $picked
    $script:Config.SelectedPortId  = $entry.Id
    Save-AppConfig $script:Config
    Populate-PortsDropdown $entry.Id
    $info = Refresh-ActiveCard
    if ($info) { $script:LastFingerprint = $info.Fingerprint }
    # Si la lista de misiones aún está vacía y el port agregado ya tiene partida, capturarla como #001
    if ($script:AllArchived.Count -eq 0 -and $info -and $info.HasSave -and $script:Config.AutoWatch) {
        $initRes = Record-GameplaySave $entry $info (T 'InitNote')
        if ($initRes.Status -eq 'saved') {
            $script:AllArchived = @(Get-AllArchivedSaves)
            $null = Refresh-ActiveCard
            Apply-GridFilter $true
            Set-Footer $initRes.Message '#4ADE80'
            return
        }
    }
    Apply-GridFilter $false
    Set-Footer (TF 'FooterAddedPortFmt' @($entry.Name)) '#4ADE80'
})

$BtnPlay.Add_Click({
    $port = Get-CurrentPort
    if (-not $port) {
        [System.Windows.MessageBox]::Show((T 'MsgNoPortSetup'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return
    }
    if (Is-PortGameRunning $port) {
        [System.Windows.MessageBox]::Show((TF 'MsgAlreadyRunning' @($port.Name)), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return
    }
    if (-not (Test-Path -LiteralPath $port.Launcher -PathType Leaf)) {
        [System.Windows.MessageBox]::Show((TF 'MsgNoLauncher' @($port.Launcher)), (T 'AppWindowTitle'), 'OK', 'Error') | Out-Null
        return
    }

    $sel = $GridSaves.SelectedItem
    $curNum = Get-ActiveCursor ''
    $principalItem = $script:AllArchived | Where-Object { $_.Number -eq $curNum } | Select-Object -First 1

    if ($sel -and $sel.Number -ne $curNum) {
        $curName = if ($principalItem) { $principalItem.MissionName } elseif ($script:LastActiveInfo) { $script:LastActiveInfo.MissionName } else { '...' }
        $pick = [System.Windows.MessageBox]::Show(
            (TF 'MsgPlayDiffBody' @($sel.NumLabel, $sel.MissionName, $curNum, $curName)),
            (T 'MsgPlayDiffTitle'), 'YesNoCancel', 'Question'
        )
        if ($pick -eq 'Cancel') { return }
        if ($pick -eq 'Yes') {
            $okPromote = Promote-SaveToPrincipal $sel $true
            if (-not $okPromote) { return }
            $script:ReopenOverlaysOnGameStart = $true
            $curNum = Get-ActiveCursor ''
            $principalItem = $script:AllArchived | Where-Object { $_.Number -eq $curNum } | Select-Object -First 1
        }
    }

    if ($principalItem) {
        $diskInfo = Inspect-SaveFolder $port.Saves
        if ($diskInfo.Sha256 -ne $principalItem.Sha256) {
            $okSync = Promote-SaveToPrincipal $principalItem $true
            if (-not $okSync) { return }
        }
    }

    Launch-CurrentPort
})

$BtnRefresh.Add_Click({
    Refresh-ArchiveList $false
    $null = Refresh-ActiveCard
    Apply-GridFilter $false
    Set-Footer (T 'FooterRefreshed')
})

$BtnToggleOverlay.Add_Click({ Toggle-BothOverlays })

$CmbOverlayCorner.Add_SelectionChanged({
    if ($script:SuppressUiEvents) { return }
    $idx = $CmbOverlayCorner.SelectedIndex
    if ($idx -ge 0 -and $idx -lt $script:CornerKeys.Count) {
        $script:Config.OverlayCorner = $script:CornerKeys[$idx]
        Save-AppConfig $script:Config
        if ($OverlayWindow.IsVisible) { Position-OverlayHud }
        Set-Footer (TF 'FooterCornerFmt' @($CmbOverlayCorner.SelectedItem)) '#B3A3CC'
    }
})

$TxtSearch.Add_TextChanged({
    $script:CurrentPage = 1
    Apply-GridFilter $false
})
$BtnPagePrev.Add_Click({
    if ($script:CurrentPage -gt 1) {
        $script:CurrentPage--
        Apply-GridFilter $false
    }
})
$BtnPageNext.Add_Click({
    if ($script:CurrentPage -lt $script:TotalPages) {
        $script:CurrentPage++
        Apply-GridFilter $false
    }
})
$BtnSetPrincipal.Add_Click({ Set-SelectedAsPrincipal })
$BtnTogglePin.Add_Click({
    $sel = $GridSaves.SelectedItem
    if (-not $sel) {
        [System.Windows.MessageBox]::Show((T 'MsgSelectFirst'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return
    }
    $newPin = -not [bool]$sel.Pinned
    if (Test-Path -LiteralPath $sel.MetaPath -PathType Leaf) {
        $meta = Get-Content -LiteralPath $sel.MetaPath -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($meta.PSObject.Properties['Pinned']) {
            $meta.Pinned = $newPin
        } else {
            $meta | Add-Member -MemberType NoteProperty -Name 'Pinned' -Value $newPin
        }
    } else {
        $meta = [pscustomobject]@{
            Id = $sel.Id; Number = $sel.Number; MissionName = $sel.MissionName; RawTitle = $sel.RawTitle
            SaveType = $sel.SaveType; Slot = $sel.Slot; PortName = $sel.PortName; CapturedAt = $sel.CapturedAt
            SaveTime = $sel.SaveTime; Sha256 = $sel.Sha256; FileCount = $sel.FileCount; Note = $sel.Note
            IsManualCap = $sel.IsManualCap; Pinned = $newPin
        }
    }
    $meta | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $sel.MetaPath -Encoding UTF8
    Refresh-ArchiveList $false
    $null = Refresh-ActiveCard
    if ($PhoneWindow.IsVisible) { Render-PhoneOverlay }
    if ($newPin) {
        Set-Footer (TF 'FooterPinnedFmt' @($sel.NumLabel, $sel.MissionName)) '#FDE68A'
    } else {
        Set-Footer (TF 'FooterUnpinnedFmt' @($sel.NumLabel, $sel.MissionName)) '#D4B8F5'
    }
})
$GridSaves.Add_SelectionChanged({ Update-SelectedButtonLabel })
$GridSaves.Add_MouseDoubleClick({
    $sel = $GridSaves.SelectedItem
    if (-not $sel) { return }
    $port = Get-CurrentPort
    if (-not $port) { return }
    if (Is-PortGameRunning $port) {
        [System.Windows.MessageBox]::Show((TF 'MsgCloseGameFirst' @("$($port.Exe).exe")), (T 'AppWindowTitle'), 'OK', 'Warning') | Out-Null
        return
    }
    $ans = [System.Windows.MessageBox]::Show(
        (TF 'MsgDblClickBody' @($sel.NumLabel, $sel.MissionName, $port.Name)),
        (T 'MsgDblClickTitle'), 'YesNoCancel', 'Question'
    )
    if ($ans -eq 'Cancel') { return }
    $ok = Promote-SaveToPrincipal $sel $true
    if ($ok -and $ans -eq 'Yes') {
        $script:ReopenOverlaysOnGameStart = $true
        Launch-CurrentPort
    }
})

$BtnCaptureNow.Add_Click({
    $port = Get-CurrentPort
    $info = Refresh-ActiveCard
    if (-not $info -or -not $info.HasSave) {
        [System.Windows.MessageBox]::Show((T 'MsgNoActiveSave'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return
    }
    $dlg = Show-DarkInputDialog (T 'MsgCaptureTitle') (T 'MsgCaptureLbl1') $info.MissionName (T 'MsgCaptureLbl2') ''
    if (-not $dlg.Ok) { return }
    if ($dlg.Val1) { $info.MissionName = $dlg.Val1 }
    $res = Append-SaveSnapshot $port $info $true $dlg.Val2 $true
    Refresh-ArchiveList $false
    $null = Refresh-ActiveCard
    Set-Footer $res.Message $(if ($res.Status -eq 'saved') { '#4ADE80' } else { '#FF7E96' })
})

$BtnStartFresh.Add_Click({
    $port = Get-CurrentPort
    if (-not $port) { return }
    if (Is-PortGameRunning $port) {
        [System.Windows.MessageBox]::Show((TF 'MsgCloseGameFirst' @("$($port.Exe).exe")), (T 'AppWindowTitle'), 'OK', 'Warning') | Out-Null
        return
    }
    $info = Refresh-ActiveCard
    $ans = [System.Windows.MessageBox]::Show(
        (TF 'MsgFreshBody' @($port.Name)),
        (T 'MsgFreshTitle'), 'YesNo', 'Question'
    )
    if ($ans -ne 'Yes') { return }

    if ($info -and $info.HasSave) {
        $uniqId  = (Get-Date).ToString('yyyyMMdd-HHmmss-fff') + '-' + [Guid]::NewGuid().ToString('N').Substring(0, 4)
        $safeDst = Join-Path $SafetyRoot ("antes-nuevo-$uniqId\saves")
        if (-not (Copy-FolderVerified $port.Saves $safeDst)) {
            [System.Windows.MessageBox]::Show((T 'MsgSafetyErr'), (T 'AppWindowTitle'), 'OK', 'Error') | Out-Null
            return
        }
    }

    if (Test-Path -LiteralPath $port.Saves) {
        Get-ChildItem -LiteralPath $port.Saves -Force | Remove-Item -Recurse -Force
    }
    Set-ActiveCursor '' 0
    $script:LastFingerprint = ''
    $script:PendingFingerprint = ''
    Refresh-ArchiveList $false
    $null = Refresh-ActiveCard
    Apply-GridFilter $false
    Set-Footer (TF 'FooterFreshDone' @($port.Name)) '#4ADE80'
})

$BtnRename.Add_Click({
    $sel = $GridSaves.SelectedItem
    if (-not $sel) { return }
    $dlg = Show-DarkInputDialog (T 'MsgRenameTitle') (T 'MsgRenameLbl1') $sel.MissionName (T 'MsgRenameLbl2') $sel.Note
    if (-not $dlg.Ok -or -not $dlg.Val1) { return }

    if (Test-Path -LiteralPath $sel.MetaPath -PathType Leaf) {
        $meta = Get-Content -LiteralPath $sel.MetaPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $meta.MissionName = $dlg.Val1
        $meta.Note        = $dlg.Val2
    } else {
        $meta = [pscustomobject]@{
            Id = $sel.Id; Number = $sel.Number; MissionName = $dlg.Val1; RawTitle = $sel.RawTitle
            SaveType = $sel.SaveType; Slot = $sel.Slot; PortName = $sel.PortName; CapturedAt = $sel.CapturedAt
            SaveTime = $sel.SaveTime; Sha256 = $sel.Sha256; FileCount = $sel.FileCount; Note = $dlg.Val2; IsManualCap = $sel.IsManualCap
        }
    }
    $meta | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $sel.MetaPath -Encoding UTF8
    Refresh-ArchiveList $false
    $null = Refresh-ActiveCard
    Set-Footer (TF 'FooterUpdatedFmt' @($sel.NumLabel, $dlg.Val1)) '#D4B8F5'
})

$BtnOpenFolder.Add_Click({
    $sel = $GridSaves.SelectedItem
    if ($sel -and (Test-Path -LiteralPath $sel.FolderPath)) {
        Start-Process explorer.exe $sel.FolderPath
    }
})

$BtnOpenArchiveRoot.Add_Click({
    Start-Process explorer.exe $DbRoot
})

$BtnDelete.Add_Click({
    $sel = $GridSaves.SelectedItem
    if (-not $sel) { return }
    if ($sel.Pinned) {
        [System.Windows.MessageBox]::Show((T 'MsgPinnedNoDelete'), (T 'AppWindowTitle'), 'OK', 'Information') | Out-Null
        return
    }
    $ans = [System.Windows.MessageBox]::Show(
        (TF 'MsgDeleteBody' @($sel.NumLabel, $sel.MissionName)),
        (T 'MsgDeleteTitle'), 'YesNo', 'Warning'
    )
    if ($ans -ne 'Yes') { return }
    $delRoot = Join-Path $SafetyRoot 'eliminados'
    New-Item -ItemType Directory -Force $delRoot | Out-Null
    $delLeaf = (Get-Date).ToString('yyyyMMdd-HHmmss-fff') + '_' + (Split-Path -Leaf $sel.FolderPath)
    Move-Item -LiteralPath $sel.FolderPath -Destination (Join-Path $delRoot $delLeaf) -Force
    Refresh-ArchiveList $false
    $null = Refresh-ActiveCard
    Set-Footer (TF 'FooterDeletedFmt' @($sel.NumLabel, $sel.MissionName)) '#FF7E96'
})

# --- Temporizador de vigilancia en vivo (cada 2.5 s) ---
$Timer = New-Object System.Windows.Threading.DispatcherTimer
$Timer.Interval = [TimeSpan]::FromMilliseconds(2500)
$Timer.Add_Tick({
    try {
        $port = Get-CurrentPort
        if (-not $port) { return }

        # Control inteligente de overlays F2 y F3 según estado del juego
        $gameProcs = @(Get-Process -Name 'vodka','larp' -ErrorAction SilentlyContinue)
        $isGameNowRunning = ($gameProcs.Count -gt 0)

        if ($script:WasGameRunning -and (-not $isGameNowRunning)) {
            # El juego acaba de cerrarse: ocultar HUD F2 (y Smartphone si no está cargando) para no quedar en el escritorio
            if ($OverlayWindow.IsVisible -or $script:OverlayPinned) {
                $OverlayToastTimer.Stop()
                $script:OverlayPinned = $false
                $script:OverlayToastText = ''
                $OverlayWindow.Hide()
                $BtnToggleOverlay.Content = T 'BtnHud'
            }
            if ($PhoneWindow.IsVisible -and (-not $script:PhoneBusy)) {
                $PhoneWindow.Hide()
            }
            $script:WasGameRunning = $false
        } elseif ($isGameNowRunning) {
            $script:WasGameRunning = $true
            $gameWindowReady = @($gameProcs | Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero }).Count -gt 0
            if ($script:ReopenOverlaysOnGameStart -and $gameWindowReady) {
                $script:ReopenOverlaysOnGameStart = $false
                # Reabrir automáticamente F2 (HUD) y F3 (Smartphone en su posición guardada) sobre el juego
                $script:OverlayPinned = $true
                $OverlayToastTimer.Stop()
                Show-OverlayHud
                $BtnToggleOverlay.Content = T 'BtnHudOn'
                if (-not $script:PhoneBusy) {
                    Open-PhoneOverlay
                }
            }
        }

        $info = Refresh-ActiveCard
        if (-not $script:Config.AutoWatch) { return }
        if (-not $info -or -not $info.HasSave) {
            $script:LastFingerprint = ''
            $script:PendingFingerprint = ''
            return
        }

        if ($info.Fingerprint -ne $script:LastFingerprint) {
            if ($info.Fingerprint -ne $script:PendingFingerprint) {
                $script:PendingFingerprint = $info.Fingerprint
                $script:PendingSince = Get-Date
                Set-Footer (TF 'FooterDetectingFmt' @($info.MissionName)) '#FFB88A'
            } elseif (((Get-Date) - $script:PendingSince).TotalSeconds -ge 2.5) {
                $res = Record-GameplaySave $port $info ''
                if ($res.Status -eq 'saved') {
                    $script:LastFingerprint = $info.Fingerprint
                    $script:PendingFingerprint = ''
                    Refresh-ArchiveList $true
                    $null = Refresh-ActiveCard
                    Apply-GridFilter $true
                    Set-Footer $res.Message '#4ADE80'
                    $verb = if ($res.UpdatedSame -or $res.Replaced) { T 'ToastUpdated' } else { T 'ToastNew' }
                    Show-OverlaySaveToast ("✓ $verb #$(('{0:D3}' -f $res.Number)) · $($info.MissionName)")
                } elseif ($res.Status -eq 'duplicate') {
                    $script:LastFingerprint = $info.Fingerprint
                    $script:PendingFingerprint = ''
                    Set-Footer $res.Message '#9E8CB8'
                } else {
                    $script:PendingSince = Get-Date
                    Set-Footer (TF 'FooterRetryingFmt' @($res.Message)) '#FFB88A'
                }
            }
        }
    } catch {
        Set-Footer $_.Exception.Message '#FF7E96'
    }
})

# --- Inicio ---
$script:AllArchived = @(Get-AllArchivedSaves)
Apply-LanguageUI

$initPort = Get-CurrentPort
$initInfo = Refresh-ActiveCard
if ($initInfo) { $script:LastFingerprint = $initInfo.Fingerprint }

if ($initPort -and $initInfo -and $initInfo.HasSave -and $script:Config.AutoWatch) {
    $curNum = Get-ActiveCursor ''
    $match = $script:AllArchived | Where-Object { $_.Sha256 -eq $initInfo.Sha256 } | Select-Object -First 1
    if ($match) {
        if ($curNum -eq 0) { Set-ActiveCursor '' $match.Number }
    } elseif ($curNum -eq 0) {
        $initRes = Record-GameplaySave $initPort $initInfo (T 'InitNote')
        if ($initRes.Status -eq 'saved') {
            $script:AllArchived = @(Get-AllArchivedSaves)
            Set-Footer $initRes.Message '#4ADE80'
        }
    }
}

$null = Refresh-ActiveCard
Apply-GridFilter $true

# Registrar tecla global única F2 (abre/cierra juntos HUD + Smartphone Vice City)
$script:HotkeyListener   = $null
$script:KeyFallbackTimer = $null
$script:F2WasDown        = $false
try {
    $script:HotkeyListener = New-Object SaveMgrF2HotkeyListener(9002)
    if ($script:HotkeyListener.IsF2Registered) {
        $script:HotkeyListener.add_HotkeyPressed({
            $Window.Dispatcher.BeginInvoke([Action]{ Toggle-BothOverlays }) | Out-Null
        })
        Set-Footer (T 'FooterReady') '#4ADE80'
    } else {
        $script:KeyFallbackTimer = New-Object System.Windows.Threading.DispatcherTimer
        $script:KeyFallbackTimer.Interval = [TimeSpan]::FromMilliseconds(120)
        $script:KeyFallbackTimer.Add_Tick({
            $d2 = (([SaveMgrOverlayNative]::GetAsyncKeyState(0x71)) -band 0x8000) -ne 0
            if ($d2 -and -not $script:F2WasDown) { Toggle-BothOverlays }
            $script:F2WasDown = $d2
        })
        $script:KeyFallbackTimer.Start()
        Set-Footer (T 'FooterReadyCompat') '#4ADE80'
    }
} catch {
    Set-Footer $_.Exception.Message '#FFB88A'
}

$Timer.Start()
$GamepadTimer.Start()
$Window.Add_Closed({
    $Timer.Stop()
    $GamepadTimer.Stop()
    $OverlayToastTimer.Stop()
    $PhoneLoadTimer.Stop()
    if ($script:KeyFallbackTimer) { $script:KeyFallbackTimer.Stop() }
    if ($script:HotkeyListener) { $script:HotkeyListener.Dispose() }
    if ($script:SingleInstanceMutex) {
        try { if ($script:SingleInstanceCreated) { $script:SingleInstanceMutex.ReleaseMutex() } } catch { }
        try { $script:SingleInstanceMutex.Dispose() } catch { }
    }
    try { $OverlayWindow.Close() } catch { }
    try { $PhoneWindow.Close() } catch { }
})
$null = $Window.ShowDialog()
