#define MyAppName "EasyRob"
#define MyAppVersion "__EASYROB_VERSION__"
#define MyAppPublisher "The Alegre Group"
#define UseBundledWheel __USE_BUNDLED_WHEEL__
#define MyAppIcon "assets\Robert_icon.ico"
#define MicromambaInstaller "assets\micromamba-win-64.exe"
#define DependencyHelper "scripts\install_easyrob.ps1"
#define UninstallHelper "scripts\uninstall_easyrob.ps1"
#define SharedEnvFile "..\shared\env.yaml"
#define RuntimeValidator "..\shared\validate_runtime.py"
#if UseBundledWheel
#define RobertWheel "..\shared\assets\__ROBERT_WHEEL_NAME__"
#endif
#define GuiLauncher "scripts\launch_easyrob.pyw"
#define MyAppIconName "Robert_icon.ico"
#define MicromambaInstallerName "micromamba-win-64.exe"
#define DependencyHelperName "install_easyrob.ps1"
#define UninstallHelperName "uninstall_easyrob.ps1"
#define SharedEnvFileName "env.yaml"
#define RuntimeValidatorName "validate_runtime.py"
#if UseBundledWheel
#define RobertWheelName "__ROBERT_WHEEL_NAME__"
#endif
#define GuiLauncherName "launch_easyrob.pyw"

[Setup]
AppId={{B2960D61-71B5-4BD2-83BB-42F2E5D1A69B}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
VersionInfoVersion={#MyAppVersion}
VersionInfoTextVersion={#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={localappdata}\Programs\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
DisableDirPage=no
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir=..\..\dist\windows
OutputBaseFilename=easyrob-{#MyAppVersion}
SetupIconFile={#MyAppIcon}
#ifdef UseFastCompression
Compression=lzma2/fast
#else
Compression=lzma2/max
#endif
SolidCompression=yes
WizardStyle=modern
SetupLogging=yes
#ifdef EnableReleaseSigning
SignTool=ReleaseSigner
SignedUninstaller=yes
#endif
UninstallDisplayName={#MyAppName}
UninstallDisplayIcon={app}\{#MyAppIconName}
Uninstallable=yes
CloseApplications=yes
RestartApplications=no
ChangesEnvironment=no
ChangesAssociations=no
AllowCancelDuringInstall=yes
ExtraDiskSpaceRequired=4000000000

[Dirs]
Name: "{app}\logs"

[Tasks]
Name: "desktopicon"; Description: "Create a desktop shortcut"; Flags: unchecked

[Files]
Source: "{#MicromambaInstaller}"; Flags: dontcopy
Source: "{#SharedEnvFile}"; Flags: dontcopy
Source: "{#RuntimeValidator}"; Flags: dontcopy
#if UseBundledWheel
Source: "{#RobertWheel}"; Flags: dontcopy
#endif
Source: "{#DependencyHelper}"; Flags: dontcopy
Source: "{#GuiLauncher}"; DestDir: "{app}"; DestName: "{#GuiLauncherName}"; Flags: ignoreversion
Source: "{#UninstallHelper}"; DestDir: "{app}"; DestName: "{#UninstallHelperName}"; Flags: ignoreversion
Source: "{#MyAppIcon}"; DestDir: "{app}"; DestName: "{#MyAppIconName}"; Flags: ignoreversion

[Icons]
Name: "{userdesktop}\{#MyAppName}"; Filename: "{app}\micromamba\envs\easyrob\pythonw.exe"; Parameters: """{app}\{#GuiLauncherName}"""; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppIconName}"; Tasks: desktopicon
Name: "{userprograms}\{#MyAppName}\{#MyAppName}"; Filename: "{app}\micromamba\envs\easyrob\pythonw.exe"; Parameters: """{app}\{#GuiLauncherName}"""; WorkingDir: "{app}"; IconFilename: "{app}\{#MyAppIconName}"

[Code]
const
  WaitObject = 0;
  WaitTimeout = 258;
  CreateSuspended = $00000004;
  CreateNoWindow = $08000000;
  JobObjectBasicAccountingInformation = 1;
  JobObjectExtendedLimitInformation = 9;
  JobObjectLimitKillOnJobClose = $00002000;
  InstallTimeoutMs = 90 * 60 * 1000;
  UninstallTimeoutMs = 5 * 60 * 1000;

type
#if PREPROCVER >= 0x07000000
  TWinHandle = NativeInt;
#else
  TWinHandle = LongWord;
#endif
  TWindowsMessage = record
    Data: array[0..47] of Byte;
  end;
  TStartupInfo = record
    Size: Cardinal;
    Reserved: array[0..99] of Byte;
  end;
  TProcessInformation = record
    ProcessHandle: TWinHandle;
    ThreadHandle: TWinHandle;
    ProcessId: Cardinal;
    ThreadId: Cardinal;
  end;
  TJobLimits = record
    TimeLimits: array[0..1] of Int64;
    Limits: Cardinal;
    Reserved: array[0..123] of Byte;
  end;
  TJobAccounting = record
    Times: array[0..3] of Int64;
    TotalPageFaults: Cardinal;
    TotalProcesses: Cardinal;
    ActiveProcesses: Cardinal;
    TotalTerminatedProcesses: Cardinal;
  end;

var
  DependencyPage: TWizardPage;
  DependencyStatusLabel: TNewStaticText;
  DependencyDetailLabel: TNewStaticText;
  DependencyProgress: TNewProgressBar;
  DependencyRunning: Boolean;
  DependencyComplete: Boolean;
  DependencyFailed: Boolean;
  DependencyStarted: Boolean;
  SetupCompleted: Boolean;
  ClosingAfterDependencyCancel: Boolean;
  ClosingAfterDependencyFailure: Boolean;
  DependencyCancelRequested: Boolean;
  DependencyStateDir: String;
  DependencyPhaseFile: String;
  DependencySuccessFile: String;
  DependencyFailureFile: String;
  FinishedWarningLabel: TNewStaticText;
  UninstallCleanupStateDir: String;
  UninstallCleanupSuccessFile: String;
  UninstallCleanupFailureFile: String;
  HelperProcess: TWinHandle;
  HelperJob: TWinHandle;

function PeekMessage(
  var Msg: TWindowsMessage; WindowHandle: TWinHandle;
  FilterMin, FilterMax, RemoveMode: LongWord): Boolean;
  external 'PeekMessageW@user32.dll stdcall';
function TranslateMessage(var Msg: TWindowsMessage): Boolean;
  external 'TranslateMessage@user32.dll stdcall';
function DispatchMessage(var Msg: TWindowsMessage): TWinHandle;
  external 'DispatchMessageW@user32.dll stdcall';
function CreateJobObject(Attributes, Name: TWinHandle): TWinHandle;
  external 'CreateJobObjectW@kernel32.dll stdcall';
function SetInformationJobObject(Job: TWinHandle; InfoClass: Cardinal;
  var Limits: TJobLimits; InfoLength: Cardinal): Boolean;
  external 'SetInformationJobObject@kernel32.dll stdcall';
function CreateProcess(ApplicationName, CommandLine: String;
  ProcessAttributes, ThreadAttributes: TWinHandle; InheritHandles: LongInt;
  CreationFlags: Cardinal; Environment, CurrentDirectory: TWinHandle;
  var StartupInfo: TStartupInfo; var ProcessInfo: TProcessInformation): Boolean;
  external 'CreateProcessW@kernel32.dll stdcall';
function AssignProcessToJobObject(Job, ProcessHandle: TWinHandle): Boolean;
  external 'AssignProcessToJobObject@kernel32.dll stdcall';
function ResumeThread(ThreadHandle: TWinHandle): Cardinal;
  external 'ResumeThread@kernel32.dll stdcall';
function TerminateProcess(ProcessHandle: TWinHandle; ExitCode: Cardinal): Boolean;
  external 'TerminateProcess@kernel32.dll stdcall';
function TerminateJobObject(Job: TWinHandle; ExitCode: Cardinal): Boolean;
  external 'TerminateJobObject@kernel32.dll stdcall';
function QueryInformationJobObject(Job: TWinHandle; InfoClass: Cardinal;
  var Accounting: TJobAccounting; InfoLength: Cardinal;
  ReturnLength: TWinHandle): Boolean;
  external 'QueryInformationJobObject@kernel32.dll stdcall';
function CloseHandle(Handle: TWinHandle): Boolean;
  external 'CloseHandle@kernel32.dll stdcall';
function WaitForSingleObject(Handle: TWinHandle; Milliseconds: Cardinal): Cardinal;
  external 'WaitForSingleObject@kernel32.dll stdcall';
function GetExitCodeProcess(ProcessHandle: TWinHandle; var ExitCode: Cardinal): Boolean;
  external 'GetExitCodeProcess@kernel32.dll stdcall';
function GetTickCount64: Int64;
  external 'GetTickCount64@kernel32.dll stdcall';

procedure ProcessPendingMessages;
var
  Msg: TWindowsMessage;
begin
  while PeekMessage(Msg, 0, 0, 0, 1) do
  begin
    TranslateMessage(Msg);
    DispatchMessage(Msg);
  end;
end;

procedure SetDependencyProgressMarquee;
begin
  DependencyProgress.Style := npbstMarquee;
  DependencyProgress.Min := 0;
  DependencyProgress.Max := 100;
  DependencyProgress.Position := 0;
end;

procedure SetDependencyProgressComplete(const ErrorState: Boolean);
begin
  DependencyProgress.Style := npbstNormal;
  DependencyProgress.Min := 0;
  DependencyProgress.Max := 100;
  DependencyProgress.Position := DependencyProgress.Max;
  if ErrorState then
    DependencyProgress.State := npbsError
  else
    DependencyProgress.State := npbsNormal;
  DependencyProgress.Update;
end;

procedure SetUninstallProgressMarquee;
begin
  UninstallProgressForm.ProgressBar.Style := npbstMarquee;
  UninstallProgressForm.ProgressBar.Min := 0;
  UninstallProgressForm.ProgressBar.Max := 100;
  UninstallProgressForm.ProgressBar.Position := 0;
  UninstallProgressForm.ProgressBar.Update;
end;

function Quote(const Value: String): String;
begin
  Result := '"' + Value + '"';
end;

function GetAppDir: String;
begin
  if WizardSilent then
    Result := ExpandConstant('{app}')
  else
    Result := WizardForm.DirEdit.Text;
end;

procedure RemovePrivateRuntime(const RemoveLogs: Boolean);
var
  AppDir: String;
begin
  AppDir := GetAppDir;
  if AppDir = '' then
    Exit;

  { These are the only external directories created by this installer. }
  DelTree(AddBackslash(AppDir) + 'micromamba', True, True, True);
  if RemoveLogs then
    DelTree(AddBackslash(AppDir) + 'logs', True, True, True);
end;

procedure StopHelperProcess;
var
  Accounting: TJobAccounting;
  Deadline: Int64;
begin
  if HelperJob <> 0 then
  begin
    TerminateJobObject(HelperJob, 1);
    Deadline := GetTickCount64 + 5000;
    while QueryInformationJobObject(HelperJob, JobObjectBasicAccountingInformation,
      Accounting, SizeOf(Accounting), 0) and (Accounting.ActiveProcesses > 0) and
      (GetTickCount64 < Deadline) do
      Sleep(50);
    CloseHandle(HelperJob);
    HelperJob := 0;
  end;
  if HelperProcess <> 0 then
  begin
    CloseHandle(HelperProcess);
    HelperProcess := 0;
  end;
end;

function StartHelperProcess(const Parameters: String): String;
var
  PowerShellExe, CommandLine: String;
  StartupInfo: TStartupInfo;
  ProcessInfo: TProcessInformation;
  Limits: TJobLimits;
  LimitsSize: Cardinal;
  Index: Integer;
begin
  Result := '';
  if IsWin64 and (SizeOf(HelperProcess) = 4) then
    PowerShellExe := ExpandConstant('{sysnative}\WindowsPowerShell\v1.0\powershell.exe')
  else
    PowerShellExe := ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe');
  CommandLine := Quote(PowerShellExe) + ' ' + Parameters;

  { The unused fields are zero in both Win32 and Win64 structures. }
  if SizeOf(HelperProcess) = 4 then
  begin
    StartupInfo.Size := 68;
    LimitsSize := 112;
  end
  else
  begin
    StartupInfo.Size := 104;
    LimitsSize := 144;
  end;
  for Index := 0 to 99 do
    StartupInfo.Reserved[Index] := 0;
  for Index := 0 to 123 do
    Limits.Reserved[Index] := 0;
  Limits.TimeLimits[0] := 0;
  Limits.TimeLimits[1] := 0;
  Limits.Limits := JobObjectLimitKillOnJobClose;

  HelperJob := CreateJobObject(0, 0);
  if HelperJob = 0 then
    Result := 'Could not create a job for the helper: ' + SysErrorMessage(DLLGetLastError)
  else if not SetInformationJobObject(HelperJob, JobObjectExtendedLimitInformation,
    Limits, LimitsSize) then
    Result := 'Could not configure the helper job: ' + SysErrorMessage(DLLGetLastError)
  else if not CreateProcess(PowerShellExe, CommandLine, 0, 0, 0,
    CreateSuspended or CreateNoWindow, 0, 0, StartupInfo, ProcessInfo) then
    Result := 'Could not start the helper: ' + SysErrorMessage(DLLGetLastError)
  else
  begin
    HelperProcess := ProcessInfo.ProcessHandle;
    { Attach before resuming so every dependency process belongs to the job. }
    if not AssignProcessToJobObject(HelperJob, HelperProcess) then
    begin
      Result := 'Could not attach the helper to its job: ' + SysErrorMessage(DLLGetLastError);
      TerminateProcess(HelperProcess, 1);
    end
    else if ResumeThread(ProcessInfo.ThreadHandle) = $FFFFFFFF then
      Result := 'Could not resume the helper: ' + SysErrorMessage(DLLGetLastError);
    CloseHandle(ProcessInfo.ThreadHandle);
  end;
end;

procedure UpdateDependencyStatus;
var
  Phase: String;
  PhaseData: AnsiString;
begin
  if not LoadStringFromFile(DependencyPhaseFile, PhaseData) then
    Exit;

  Phase := Trim(String(PhaseData));
  if Phase = 'micromamba' then
  begin
    DependencyStatusLabel.Caption :=
      'Step 1 of 3: Installing the private Micromamba runtime...';
    DependencyDetailLabel.Caption :=
      'This copy is isolated inside EasyRob and does not modify your Conda installation.';
  end
  else if Phase = 'environment' then
  begin
    DependencyStatusLabel.Caption :=
      'Step 2 of 3: Creating the Conda environment from env.yaml...';
    DependencyDetailLabel.Caption :=
      'Conda is creating the EasyRob environment directly from the shared environment definition.';
  end
  else if Phase = 'robert' then
  begin
    DependencyStatusLabel.Caption :=
      'Step 2 of 3: Installing bundled ROBERT...';
    DependencyDetailLabel.Caption :=
      'Installing ROBERT from the wheel included in this installer.';
  end
  else if Phase = 'validate' then
  begin
    DependencyStatusLabel.Caption :=
      'Step 3 of 3: Validating the EasyRob launcher...';
    DependencyDetailLabel.Caption :=
      'Checking that the GUI entry point was created correctly.';
  end;
  DependencyStatusLabel.Update;
  DependencyDetailLabel.Update;
end;

function RunHelper(const Parameters, Description: String; TimeoutMs: Cardinal;
  IsDependencyInstall: Boolean; var ExitCode: Cardinal): String;
var
  Deadline: Int64;
  WaitResult: Cardinal;
begin
  ExitCode := 1;
  Deadline := GetTickCount64 + TimeoutMs;
  try
    Result := StartHelperProcess(Parameters);
    if Result <> '' then
      Exit;
    repeat
      if IsDependencyInstall then
      begin
        UpdateDependencyStatus;
        if DependencyCancelRequested then
          Exit;
      end;
      ProcessPendingMessages;
      WaitResult := WaitForSingleObject(HelperProcess, 90);
      if WaitResult = WaitObject then
      begin
        if not GetExitCodeProcess(HelperProcess, ExitCode) then
          Result := 'Could not read the helper exit status: ' + SysErrorMessage(DLLGetLastError);
        Exit;
      end;
      if WaitResult <> WaitTimeout then
      begin
        Result := 'Could not wait for the helper: ' + SysErrorMessage(DLLGetLastError);
        Exit;
      end;
    until GetTickCount64 >= Deadline;
    Result := Description + ' timed out after ' + IntToStr(TimeoutMs div 60000) + ' minutes.';
  finally
    StopHelperProcess;
  end;
end;

function StartDependencyInstall: String;
var
  Parameters: String;
  ResultCode: Cardinal;
  FailureText: String;
  FailureData: AnsiString;
begin
  Result := '';
  { Every attempt starts from a clean EasyRob-owned runtime. }
  RemovePrivateRuntime(True);

  ExtractTemporaryFile('{#MicromambaInstallerName}');
  ExtractTemporaryFile('{#SharedEnvFileName}');
  ExtractTemporaryFile('{#RuntimeValidatorName}');
#if UseBundledWheel
  ExtractTemporaryFile('{#RobertWheelName}');
#endif
  ExtractTemporaryFile('{#DependencyHelperName}');

  DependencyRunning := True;
  DependencyComplete := False;
  DependencyFailed := False;
  DependencyStarted := True;
  DependencyCancelRequested := False;

  DelTree(DependencyStateDir, True, True, True);
  ForceDirectories(DependencyStateDir);

  WizardForm.NextButton.Enabled := False;
  WizardForm.BackButton.Enabled := False;
  WizardForm.NextButton.Caption := '&Install';
  DependencyProgress.State := npbsNormal;
  SetDependencyProgressMarquee;
  DependencyStatusLabel.Caption := 'Installing EasyRob dependencies...';
  DependencyDetailLabel.Caption :=
    'Please wait. Installation can take 5 to 10 minutes on some systems and requires at least 4 GB of free disk space. You can safely stop this process using Cancel.';

  Parameters :=
    '-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden ' +
    '-ExecutionPolicy Bypass -File ' +
    Quote(ExpandConstant('{tmp}\{#DependencyHelperName}')) +
    ' -InstallDir ' + Quote(GetAppDir) +
    ' -MicromambaInstaller ' +
      Quote(ExpandConstant('{tmp}\{#MicromambaInstallerName}')) +
    ' -EnvFile ' + Quote(ExpandConstant('{tmp}\{#SharedEnvFileName}')) +
    ' -ExpectedVersion ' + Quote('{#MyAppVersion}') +
    ' -RuntimeValidator ' + Quote(ExpandConstant('{tmp}\{#RuntimeValidatorName}')) +
#if UseBundledWheel
    ' -RobertWheel ' + Quote(ExpandConstant('{tmp}\{#RobertWheelName}')) +
#endif
    ' -StateDir ' + Quote(DependencyStateDir);

  Log('Starting clean EasyRob dependency installation.');
  FailureText := RunHelper(Parameters, 'Dependency installation', InstallTimeoutMs, True, ResultCode);

  UpdateDependencyStatus;
  DependencyRunning := False;
  if DependencyCancelRequested then
  begin
    Log('Dependency installation cancelled by the user.');
    RemovePrivateRuntime(True);
    ClosingAfterDependencyCancel := True;
    if WizardSilent then
      Result := 'Dependency installation was cancelled.'
    else
      WizardForm.Close;
    Exit;
  end;

  if (FailureText = '') and (ResultCode = 0) and
    FileExists(DependencySuccessFile) and not FileExists(DependencyFailureFile) then
  begin
    DependencyComplete := True;
    DependencyFailed := False;
    SetDependencyProgressComplete(False);
    DependencyStatusLabel.Caption := 'EasyRob dependencies installed successfully.';
    DependencyDetailLabel.Caption :=
      'Click Next to copy the launcher and create the shortcuts.';
    WizardForm.NextButton.Caption := '&Next >';
    WizardForm.NextButton.Enabled := True;
    WizardForm.BackButton.Enabled := False;
  end
  else
  begin
    DependencyComplete := False;
    DependencyFailed := True;
    RemovePrivateRuntime(False);
    SetDependencyProgressComplete(True);
    DependencyStatusLabel.Caption := 'The EasyRob environment could not be installed.';
    DependencyDetailLabel.Caption :=
      'Installation stopped. Diagnostic logs were kept for support.';
    WizardForm.NextButton.Enabled := False;
    WizardForm.BackButton.Enabled := False;
    WizardForm.CancelButton.Enabled := True;
    if (FailureText = '') and LoadStringFromFile(DependencyFailureFile, FailureData) then
      FailureText := Trim(String(FailureData));
    if FailureText = '' then
      FailureText := 'The dependency helper exited without completing setup (exit code ' +
        IntToStr(ResultCode) + ').';
    Result := FailureText + #13#10 + #13#10 +
      'Diagnostic logs: ' + AddBackslash(GetAppDir) + 'logs' + #13#10 +
      'Contact: miguel.martinez@csic.es';
    Log(Result);
    if not WizardSilent then
    begin
      SuppressibleMsgBox(Result, mbError, MB_OK, IDOK);
      ClosingAfterDependencyFailure := True;
      WizardForm.Close;
    end;
  end;
end;

procedure InitializeWizard;
begin
  WizardForm.WelcomeLabel2.Caption :=
    'EasyRob installs its own private runtime automatically.' + #13#10#13#10 +
    'After you continue, setup and the first launch can take a few minutes on some systems.' + #13#10 +
    'If Windows takes a moment to respond, please wait and do not click again.';

  DependencyStateDir := ExpandConstant('{tmp}\EasyRobDependencyState');
  DependencyPhaseFile := AddBackslash(DependencyStateDir) + 'phase.txt';
  DependencySuccessFile := AddBackslash(DependencyStateDir) + 'success.flag';
  DependencyFailureFile := AddBackslash(DependencyStateDir) + 'failure.txt';
  DependencyPage := CreateCustomPage(
    wpReady,
    'Installing EasyRob dependencies',
    'Micromamba and the isolated easyrob environment will be installed now. This can take 5 to 10 minutes.');

  DependencyStatusLabel := TNewStaticText.Create(DependencyPage);
  DependencyStatusLabel.Parent := DependencyPage.Surface;
  DependencyStatusLabel.Left := 0;
  DependencyStatusLabel.Top := ScaleY(16);
  DependencyStatusLabel.Width := DependencyPage.SurfaceWidth;
  DependencyStatusLabel.Caption := 'Preparing the EasyRob installation...';

  DependencyProgress := TNewProgressBar.Create(DependencyPage);
  DependencyProgress.Parent := DependencyPage.Surface;
  DependencyProgress.Left := 0;
  DependencyProgress.Top := DependencyStatusLabel.Top + ScaleY(32);
  DependencyProgress.Width := DependencyPage.SurfaceWidth;
  DependencyProgress.Height := ScaleY(20);
  SetDependencyProgressMarquee;

  DependencyDetailLabel := TNewStaticText.Create(DependencyPage);
  DependencyDetailLabel.Parent := DependencyPage.Surface;
  DependencyDetailLabel.Left := 0;
  DependencyDetailLabel.Top := DependencyProgress.Top + ScaleY(36);
  DependencyDetailLabel.Width := DependencyPage.SurfaceWidth;
  DependencyDetailLabel.AutoSize := False;
  DependencyDetailLabel.WordWrap := True;
  DependencyDetailLabel.Height := ScaleY(48);
  DependencyDetailLabel.Caption :=
    'All installation steps will run in this window. Installation can take 5 to 10 minutes on some systems and requires at least 4 GB of free disk space.';

  FinishedWarningLabel := TNewStaticText.Create(WizardForm);
  FinishedWarningLabel.Parent := WizardForm.FinishedLabel.Parent;
  FinishedWarningLabel.Left := WizardForm.FinishedLabel.Left;
  FinishedWarningLabel.Top :=
    WizardForm.FinishedLabel.Top + WizardForm.FinishedLabel.Height + ScaleY(20);
  FinishedWarningLabel.Width := WizardForm.FinishedLabel.Width;
  FinishedWarningLabel.Height := ScaleY(44);
  FinishedWarningLabel.AutoSize := False;
  FinishedWarningLabel.WordWrap := True;
  FinishedWarningLabel.Font.Style := [fsBold];
  FinishedWarningLabel.Caption := '';
end;

function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := WizardSilent and (PageID = DependencyPage.ID);
end;

procedure CurPageChanged(CurPageID: Integer);
begin
  if (CurPageID = DependencyPage.ID) and not WizardSilent then
  begin
    WizardForm.CancelButton.Enabled := True;
    if DependencyComplete then
    begin
      WizardForm.NextButton.Caption := '&Next >';
      WizardForm.NextButton.Enabled := True;
      WizardForm.BackButton.Enabled := False;
    end
    else if not DependencyRunning then
      StartDependencyInstall;
  end;

  if CurPageID = wpFinished then
  begin
    WizardForm.FinishedLabel.Caption :=
      'Setup has finished installing EasyRob on your computer.' + #13#10#13#10 +
      'You can launch it from the Start menu or by searching for "EasyRob" in Windows.';
    FinishedWarningLabel.Caption :=
      'IMPORTANT: The first launch of EasyRob may take a little longer while Windows prepares and scans the new environment. When you open it, an "EasyRob is opening..." message will appear and close automatically when the app is ready.';
  end;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
begin
  Result := True;
  if CurPageID = DependencyPage.ID then
  begin
    if DependencyComplete then
      Result := True
    else if DependencyFailed then
    begin
      StartDependencyInstall;
      Result := False;
    end
    else
      Result := False;
  end;
end;

function BackButtonClick(CurPageID: Integer): Boolean;
begin
  Result := not ((CurPageID = DependencyPage.ID) and DependencyRunning);
end;

procedure CancelButtonClick(
  CurPageID: Integer; var Cancel, Confirm: Boolean);
begin
  if ClosingAfterDependencyCancel then
  begin
    Confirm := False;
    Cancel := True;
    Exit;
  end;

  if ClosingAfterDependencyFailure then
  begin
    Confirm := False;
    Cancel := True;
    Exit;
  end;

  if DependencyStarted and not SetupCompleted then
  begin
    Confirm := False;
    if MsgBox(
      'Cancel the EasyRob installation?' + #13#10 + #13#10 +
      'The current Micromamba process will be stopped and only the ' +
      'private EasyRob runtime will be removed.',
      mbConfirmation,
      MB_YESNO) = IDYES then
    begin
      if DependencyRunning then
      begin
        DependencyCancelRequested := True;
        DependencyStatusLabel.Caption := 'Cancelling and removing partial files...';
        DependencyStatusLabel.Update;
        Cancel := False;
      end
      else
      begin
        Cancel := True;
        RemovePrivateRuntime(not DependencyFailed);
      end;
    end
    else
      Cancel := False;
  end;
end;

procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssDone then
    SetupCompleted := True;
end;

function PrepareToInstall(var NeedsRestart: Boolean): String;
begin
  Result := '';
  if WizardSilent and not DependencyComplete then
    Result := StartDependencyInstall;
end;

procedure DeinitializeSetup;
begin
  StopHelperProcess;
  if DependencyStarted and not SetupCompleted then
    RemovePrivateRuntime(not DependencyFailed);
  DelTree(DependencyStateDir, True, True, True);
end;

function InitializeSetup(): Boolean;
begin
  DependencyRunning := False;
  DependencyComplete := False;
  DependencyFailed := False;
  DependencyStarted := False;
  SetupCompleted := False;
  ClosingAfterDependencyCancel := False;
  ClosingAfterDependencyFailure := False;
  DependencyCancelRequested := False;
  Result := True;
end;

procedure StartUninstallCleanup;
var
  Parameters: String;
  ResultCode: Cardinal;
  FailureData: AnsiString;
  FailureText: String;
begin
  DelTree(UninstallCleanupStateDir, True, True, True);
  ForceDirectories(UninstallCleanupStateDir);

  if not UninstallSilent then
  begin
    UninstallProgressForm.StatusLabel.Caption :=
      'Removing the private EasyRob runtime...';
    UninstallProgressForm.StatusLabel.Update;
  end;

  Parameters :=
    '-NoLogo -NoProfile -NonInteractive -WindowStyle Hidden ' +
    '-ExecutionPolicy Bypass -File ' +
    Quote(AddBackslash(ExpandConstant('{app}')) + '{#UninstallHelperName}') +
    ' -InstallDir ' + Quote(ExpandConstant('{app}')) +
    ' -StateDir ' + Quote(UninstallCleanupStateDir);

  FailureText := RunHelper(Parameters, 'Runtime cleanup', UninstallTimeoutMs, False, ResultCode);
  if (FailureText = '') and (ResultCode = 0) and FileExists(UninstallCleanupSuccessFile) and
    not FileExists(UninstallCleanupFailureFile) then
    Exit;

  if (FailureText = '') and LoadStringFromFile(UninstallCleanupFailureFile, FailureData) then
    FailureText := Trim(String(FailureData));
  if FailureText = '' then
    FailureText := 'The cleanup helper exited before completing cleanup (exit code ' +
      IntToStr(ResultCode) + ').';
  Log('EasyRob runtime cleanup reported an issue: ' + FailureText);
  if not UninstallSilent then
  begin
    SuppressibleMsgBox('EasyRob runtime cleanup reported an issue:' + #13#10 + #13#10 +
      FailureText, mbInformation, MB_OK, IDOK);
  end;
end;

function InitializeUninstall(): Boolean;
begin
  UninstallCleanupStateDir := ExpandConstant('{tmp}\EasyRobUninstallState');
  UninstallCleanupSuccessFile :=
    AddBackslash(UninstallCleanupStateDir) + 'success.flag';
  UninstallCleanupFailureFile :=
    AddBackslash(UninstallCleanupStateDir) + 'failure.txt';
  Result := True;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
begin
  if CurUninstallStep = usUninstall then
    StartUninstallCleanup;
end;

procedure InitializeUninstallProgressForm;
begin
  if not UninstallSilent then
    SetUninstallProgressMarquee;
end;

procedure DeinitializeUninstall;
begin
  StopHelperProcess;
  DelTree(UninstallCleanupStateDir, True, True, True);
end;
