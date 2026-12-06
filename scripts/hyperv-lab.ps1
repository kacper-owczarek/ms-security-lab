# Run as Administrator on the Hyper-V host
$vmRoot    = "C:\Hyper-V\mslab"
$isoServer = "C:\ISO\WindowsServer2025-eval.iso"
$isoClient = "C:\ISO\Windows11-Enterprise-eval.iso"
New-Item -ItemType Directory -Force -Path $vmRoot | Out-Null

function New-LabVM {
    param([string]$Name, [string]$Iso, [int64]$MemoryGB, [switch]$StaticMemory, [switch]$Tpm)
    New-VM -Name $Name -Generation 2 -MemoryStartupBytes ($MemoryGB * 1GB) -Path $vmRoot `
        -NewVHDPath "$vmRoot\$Name.vhdx" -NewVHDSizeBytes 80GB -SwitchName "LabSwitch" | Out-Null
    Set-VMProcessor -VMName $Name -Count 2
    if ($StaticMemory) { Set-VMMemory -VMName $Name -DynamicMemoryEnabled $false }
    if ($Tpm) { Set-VMKeyProtector -VMName $Name -NewLocalKeyProtector; Enable-VMTPM -VMName $Name }
    Add-VMDvdDrive -VMName $Name -Path $Iso
    Set-VMFirmware -VMName $Name -FirstBootDevice (Get-VMDvdDrive -VMName $Name)
    Set-VM -VMName $Name -AutomaticCheckpointsEnabled $false
}

New-LabVM -Name DC01 -Iso $isoServer -MemoryGB 6 -StaticMemory
New-LabVM -Name WS01 -Iso $isoClient -MemoryGB 4 -Tpm
New-LabVM -Name WS02 -Iso $isoClient -MemoryGB 4 -Tpm