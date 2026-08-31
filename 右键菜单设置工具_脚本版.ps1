# 右键菜单设置工具（脚本版）——免数字签名，不触发智能应用控制（SAC）拦截
# 用法：双击同目录的“右键菜单设置工具_脚本版.bat”（自动请求管理员）
# 注意：点击操作按钮会修改注册表（仅桌面右键菜单相关），不影响其他软件正常运行

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$script:statusLabel = $null
$script:logBox = $null

function Show-Confirm($msg) {
    $r = [System.Windows.Forms.MessageBox]::Show($msg, "确认操作", [System.Windows.Forms.MessageBoxButtons]::YesNo, [System.Windows.Forms.MessageBoxIcon]::Warning)
    return ($r -eq [System.Windows.Forms.DialogResult]::Yes)
}

function Write-Log($msg) {
    $script:logBox.AppendText("[" + (Get-Date -Format "HH:mm:ss") + "] " + $msg + [Environment]::NewLine) | Out-Null
}

function Test-ClassicMenuActive {
    $guidTweak = "{86ca1aa0-34aa-4e8b-a509-50c905baa2a2}"
    $guidReal = "{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}"
    if (Test-Path -LiteralPath ("Registry::HKEY_CURRENT_USER\Software\Classes\CLSID\" + $guidTweak)) { return $true }
    if (Test-Path -LiteralPath ("Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\CLSID\" + $guidTweak)) { return $true }
    foreach ($r in @("Registry::HKEY_CURRENT_USER\Software\Classes\CLSID\" + $guidReal, "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\CLSID\" + $guidReal)) {
        if (-not (Test-Path -LiteralPath $r)) { continue }
        $srv = $r + "\InprocServer32"
        if (-not (Test-Path -LiteralPath $srv)) { return $true }
        $def = [string](Get-ItemProperty -LiteralPath $srv -ErrorAction SilentlyContinue).'(default)'
        if ([string]::IsNullOrWhiteSpace($def)) { return $true }
    }
    return $false
}

function Find-NvidiaItems {
    $base = "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\Directory\Background\shellex\ContextMenuHandlers"
    $known = @("{F2E8B4A1-9C7D-4F6E-B3A5-8D2C1F4E9B7A}", "{3D1975AF-48C6-4f8e-A182-BE0E08FA86A9}")
    $items = @()
    $root = Get-Item -LiteralPath $base -ErrorAction SilentlyContinue
    if (-not $root) { return $items }
    foreach ($name in $root.GetSubKeyNames()) {
        $clsid = ""
        try { $clsid = [string](Get-Item -LiteralPath ($base + "\" + $name)).GetValue('') } catch { }
        if (-not $clsid) { continue }
        $dll = ""
        $srv = Get-ItemProperty -LiteralPath ("Registry::HKEY_CLASSES_ROOT\CLSID\" + $clsid + "\InprocServer32") -ErrorAction SilentlyContinue
        if ($srv) { $dll = [string]$srv.'(default)' }
        if (-not $dll) { continue }
        $expanded = [Environment]::ExpandEnvironmentVariables($dll)
        $isNv = ($expanded -match "NVIDIA") -or ($known -contains $clsid)
        if ($isNv) { $items += [pscustomobject]@{ Name = $name; Clsid = $clsid; Dll = $expanded } }
    }
    return $items
}

function Update-Status {
    $style = if (Test-ClassicMenuActive) { "Win10 经典菜单（已切换）" } else { "Win11 默认菜单" }
    $nv = Find-NvidiaItems
    $nvText = if ($nv.Count -eq 0) { "未检测到 NVIDIA 桌面右键菜单项" } else { "检测到 " + $nv.Count + " 项：" + (($nv | ForEach-Object { $_.Name }) -join "、") }
    $script:statusLabel.Text = "当前状态：" + [Environment]::NewLine + "  右键菜单风格：" + $style + [Environment]::NewLine + "  NVIDIA 桌面右键项：" + $nvText
}

function Invoke-SwitchWin10 {
    if (-not (Show-Confirm "将右键菜单切换为 Win10 经典完整菜单？`r`n可随时用“恢复 Win11 默认”改回。")) { return }
    try {
        $key1 = "Registry::HKEY_CURRENT_USER\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905baa2a2}\InprocServer32"
        New-Item -Path $key1 -Force | Out-Null
        Set-ItemProperty -Path $key1 -Name "(default)" -Value "" -Type String -Force
        $key2 = "Registry::HKEY_CURRENT_USER\Software\Classes\CLSID\{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}\InprocServer32"
        New-Item -Path $key2 -Force | Out-Null
        Set-ItemProperty -Path $key2 -Name "(default)" -Value "" -Type String -Force
        Write-Log "已切换为 Win10 经典右键菜单。请重启资源管理器或重启电脑生效。"
    } catch { Write-Log ("切换失败：" + $_.Exception.Message) }
    Update-Status
}

function Invoke-RestoreWin11 {
    if (-not (Show-Confirm "恢复 Win11 默认右键菜单？`r`n将移除所有已应用的“Win10 样式”切换设置。")) { return }
    try {
        $guidTweak = "{86ca1aa0-34aa-4e8b-a509-50c905baa2a2}"
        $guidReal = "{86ca1aa0-34aa-4e8b-a509-50c905bae2a2}"
        foreach ($p in @("Registry::HKEY_CURRENT_USER\Software\Classes\CLSID\" + $guidTweak, "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\CLSID\" + $guidTweak)) {
            if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue }
        }
        foreach ($r in @("Registry::HKEY_CURRENT_USER\Software\Classes\CLSID\" + $guidReal, "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\CLSID\" + $guidReal)) {
            if (-not (Test-Path -LiteralPath $r)) { continue }
            $srv = $r + "\InprocServer32"
            $noServer = -not (Test-Path -LiteralPath $srv)
            $def = ""
            if (-not $noServer) { $def = [string](Get-ItemProperty -LiteralPath $srv -ErrorAction SilentlyContinue).'(default)' }
            if ($noServer -or [string]::IsNullOrWhiteSpace($def)) {
                if ($r -like "*HKEY_CURRENT_USER*") {
                    Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue
                } else {
                    if (-not (Test-Path -LiteralPath $srv)) { New-Item -Path $srv -Force | Out-Null }
                    Set-ItemProperty -LiteralPath $srv -Name "(default)" -Value "C:\Windows\System32\Windows.UI.FileExplorer.dll" -Type String -Force -ErrorAction SilentlyContinue
                }
            }
        }
        if (Test-ClassicMenuActive) { Write-Log "仍有切换设置残留，请再次检查。" } else { Write-Log "已恢复 Win11 默认右键菜单。请重启资源管理器或重启电脑生效。" }
    } catch { Write-Log ("恢复失败：" + $_.Exception.Message) }
    Update-Status
}

function Invoke-DeleteNvidia {
    $items = Find-NvidiaItems
    if ($items.Count -eq 0) { Write-Log "未检测到 NVIDIA 桌面右键菜单项，无需处理。"; return }
    $msg = "将删除以下 NVIDIA 桌面右键菜单项：" + [Environment]::NewLine
    foreach ($it in $items) { $msg += "  - " + $it.Name + "  (" + $it.Dll + ")" + [Environment]::NewLine }
    $msg += "删除前会自动备份到程序同目录。确定继续？"
    if (-not (Show-Confirm $msg)) { return }
    try {
        $base = "HKEY_LOCAL_MACHINE\SOFTWARE\Classes\Directory\Background\shellex\ContextMenuHandlers"
        $backup = Join-Path $PSScriptRoot "NVIDIA右键菜单备份.reg"
        reg.exe export $base $backup /y | Out-Null
        Write-Log ("已备份到：" + $backup)
        foreach ($it in $items) {
            $p = "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\Directory\Background\shellex\ContextMenuHandlers\" + $it.Name
            Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction Stop
            Write-Log ("已删除：" + $it.Name)
        }
        Write-Log "完成。请重启资源管理器或重启电脑后测试右键。"
    } catch { Write-Log ("删除失败：" + $_.Exception.Message) }
    Update-Status
}

function Invoke-RestoreNvidia {
    if (-not (Show-Confirm "恢复 NVIDIA 桌面右键菜单？`r`n优先使用删除时生成的备份，无备份则按通用 CLSID 恢复。")) { return }
    try {
        $base = "Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Classes\Directory\Background\shellex\ContextMenuHandlers"
        $backup = Join-Path $PSScriptRoot "NVIDIA右键菜单备份.reg"
        if (Test-Path -LiteralPath $backup) {
            reg.exe import $backup | Out-Null
            Write-Log "已从备份文件恢复。"
        } else {
            Write-Log "未找到备份文件，按通用 CLSID 恢复（若该机 NVIDIA 版本不同，菜单项可能无效）。"
            New-Item -Path ($base + "\nvappdesktopcontext") -Force | Out-Null
            Set-ItemProperty -Path ($base + "\nvappdesktopcontext") -Name "(default)" -Value "{F2E8B4A1-9C7D-4F6E-B3A5-8D2C1F4E9B7A}" -Type String -Force
            New-Item -Path ($base + "\nvcpldesktopcontext") -Force | Out-Null
            Set-ItemProperty -Path ($base + "\nvcpldesktopcontext") -Name "(default)" -Value "{3D1975AF-48C6-4f8e-A182-BE0E08FA86A9}" -Type String -Force
        }
        Write-Log "完成。请重启资源管理器或重启电脑生效。"
    } catch { Write-Log ("恢复失败：" + $_.Exception.Message) }
    Update-Status
}

function Invoke-RestartExplorer {
    if (-not (Show-Confirm "重启资源管理器？`r`n桌面和任务栏会闪一下，请先保存正在编辑的内容。")) { return }
    try {
        Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
        Start-Sleep -Milliseconds 1500
        Start-Process explorer.exe
        Write-Log "资源管理器已重启。"
    } catch { Write-Log ("重启资源管理器失败：" + $_.Exception.Message) }
}

function Show-HelpGuide {
    $guide = "右键菜单设置工具 使用指南`r`n`r`n" +
        "1. 状态区：打开即显示当前菜单风格（Win10 经典 / Win11 默认）和检测到的 NVIDIA 桌面右键项。`r`n" +
        "2. 切换 Win10 风格右键菜单：右键后直接显示完整长菜单，需重启资源管理器或重启电脑生效。`r`n" +
        "3. 恢复 Win11 默认右键菜单：回到 Win11 紧凑菜单，需重启资源管理器生效。`r`n" +
        "4. 删除 NVIDIA 桌面右键菜单：解决桌面右键卡顿；删除前自动备份到程序同目录（NVIDIA右键菜单备份.reg），可用恢复按钮还原。`r`n" +
        "5. 恢复 NVIDIA 桌面右键菜单：优先用备份还原；无备份时按通用 CLSID 恢复。`r`n" +
        "6. 重启资源管理器：让菜单修改立即生效（桌面/任务栏会闪一下）。`r`n" +
        "7. 权限：本程序需要管理员权限（启动时弹 UAC）。`r`n" +
        "8. 影响范围：只修改桌面右键菜单相关注册表项，不影响其他软件。`r`n" +
        "9. 跨电脑：脚本版需 .bat 和 .ps1 两个文件放一起复制；exe 可能被智能应用控制拦截。`r`n" +
        "10. 每次改动后请重启资源管理器或重启电脑。"
    [System.Windows.Forms.MessageBox]::Show($guide, "帮助 - 操作指南", [System.Windows.Forms.MessageBoxButtons]::OK, [System.Windows.Forms.MessageBoxIcon]::Information) | Out-Null
}

# 管理员检查
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    [System.Windows.Forms.MessageBox]::Show("请以管理员身份运行（双击同目录的 .bat 会自动请求管理员权限）。", "提示", "OK", "Warning") | Out-Null
    exit 1
}

# 界面
$form = New-Object System.Windows.Forms.Form
$form.Text = "右键菜单设置工具（脚本版）"
$form.ClientSize = New-Object System.Drawing.Size(620, 520)
$form.StartPosition = "CenterScreen"
$form.FormBorderStyle = "FixedSingle"
$form.MaximizeBox = $false
$form.Font = New-Object System.Drawing.Font("Microsoft YaHei UI", 9)

$script:statusLabel = New-Object System.Windows.Forms.Label
$script:statusLabel.Location = New-Object System.Drawing.Point(15, 15)
$script:statusLabel.Size = New-Object System.Drawing.Size(575, 78)
$script:statusLabel.BorderStyle = "Fixed3D"
$script:statusLabel.Padding = New-Object System.Windows.Forms.Padding(6)
$script:statusLabel.Text = "正在检测..."
$form.Controls.Add($script:statusLabel)

$btnRefresh = New-Object System.Windows.Forms.Button
$btnRefresh.Text = "刷新状态"
$btnRefresh.Location = New-Object System.Drawing.Point(15, 100)
$btnRefresh.Size = New-Object System.Drawing.Size(100, 30)
$btnRefresh.Add_Click({ Update-Status; Write-Log "状态已刷新。" })
$form.Controls.Add($btnRefresh)

$btnHelp = New-Object System.Windows.Forms.Button
$btnHelp.Text = "帮助"
$btnHelp.Location = New-Object System.Drawing.Point(125, 100)
$btnHelp.Size = New-Object System.Drawing.Size(100, 30)
$btnHelp.Add_Click({ Show-HelpGuide })
$form.Controls.Add($btnHelp)

$funcGroup = New-Object System.Windows.Forms.GroupBox
$funcGroup.Text = "功能操作"
$funcGroup.Location = New-Object System.Drawing.Point(15, 145)
$funcGroup.Size = New-Object System.Drawing.Size(575, 145)

$btnWin10 = New-Object System.Windows.Forms.Button
$btnWin10.Text = "切换 Win10 风格右键菜单"
$btnWin10.Location = New-Object System.Drawing.Point(25, 30)
$btnWin10.Size = New-Object System.Drawing.Size(260, 38)
$btnWin10.Add_Click({ Invoke-SwitchWin10 })
$funcGroup.Controls.Add($btnWin10)

$btnWin11 = New-Object System.Windows.Forms.Button
$btnWin11.Text = "恢复 Win11 默认右键菜单"
$btnWin11.Location = New-Object System.Drawing.Point(305, 30)
$btnWin11.Size = New-Object System.Drawing.Size(260, 38)
$btnWin11.Add_Click({ Invoke-RestoreWin11 })
$funcGroup.Controls.Add($btnWin11)

$btnDelNv = New-Object System.Windows.Forms.Button
$btnDelNv.Text = "删除 NVIDIA 桌面右键菜单"
$btnDelNv.Location = New-Object System.Drawing.Point(25, 85)
$btnDelNv.Size = New-Object System.Drawing.Size(260, 38)
$btnDelNv.Add_Click({ Invoke-DeleteNvidia })
$funcGroup.Controls.Add($btnDelNv)

$btnResNv = New-Object System.Windows.Forms.Button
$btnResNv.Text = "恢复 NVIDIA 桌面右键菜单"
$btnResNv.Location = New-Object System.Drawing.Point(305, 85)
$btnResNv.Size = New-Object System.Drawing.Size(260, 38)
$btnResNv.Add_Click({ Invoke-RestoreNvidia })
$funcGroup.Controls.Add($btnResNv)

$form.Controls.Add($funcGroup)

$btnRestart = New-Object System.Windows.Forms.Button
$btnRestart.Text = "重启资源管理器（让菜单修改立即生效）"
$btnRestart.Location = New-Object System.Drawing.Point(15, 305)
$btnRestart.Size = New-Object System.Drawing.Size(575, 34)
$btnRestart.Add_Click({ Invoke-RestartExplorer })
$form.Controls.Add($btnRestart)

$logGroup = New-Object System.Windows.Forms.GroupBox
$logGroup.Text = "操作结果"
$logGroup.Location = New-Object System.Drawing.Point(15, 350)
$logGroup.Size = New-Object System.Drawing.Size(575, 145)

$script:logBox = New-Object System.Windows.Forms.TextBox
$script:logBox.Multiline = $true
$script:logBox.ReadOnly = $true
$script:logBox.ScrollBars = "Vertical"
$script:logBox.BackColor = [System.Drawing.Color]::White
$script:logBox.Location = New-Object System.Drawing.Point(10, 22)
$script:logBox.Size = New-Object System.Drawing.Size(555, 113)
$logGroup.Controls.Add($script:logBox)
$form.Controls.Add($logGroup)

$form.Add_Shown({ Update-Status })
[System.Windows.Forms.Application]::Run($form)