if "%PACKER_BUILDER_TYPE:~0,6%"=="hyperv" (
  echo "Skip compact steps in Hyper-V build."
  goto :eof
)
if not exist "C:\Windows\Temp\7z1900-x64.msi" (
	powershell -Command "(New-Object System.Net.WebClient).DownloadFile('https://www.7-zip.org/a/7z1900-x64.msi', 'C:\Windows\Temp\7z1900-x64.msi')" <NUL
)
msiexec /qb /i C:\Windows\Temp\7z1900-x64.msi

if not exist "C:\Windows\Temp\ultradefrag.zip" (
	powershell -Command "(New-Object System.Net.WebClient).DownloadFile('https://downloads.sourceforge.net/project/ultradefrag/stable-release/6.1.0/ultradefrag-portable-6.1.0.bin.amd64.zip', 'C:\Windows\Temp\ultradefrag.zip')" <NUL
)

if not exist "C:\Windows\Temp\ultradefrag-portable-6.1.0.amd64\udefrag.exe" (
	cmd /c ""C:\Program Files\7-Zip\7z.exe" x C:\Windows\Temp\ultradefrag.zip -oC:\Windows\Temp"
)

if not exist "C:\Windows\Temp\SDelete.zip" (
  powershell -Command "(New-Object System.Net.WebClient).DownloadFile('https://download.sysinternals.com/files/SDelete.zip', 'C:\Windows\Temp\SDelete.zip')" <NUL
  powershell -Command "(New-Object System.Net.WebClient).DownloadFile('https://vagrantboxes.blob.core.windows.net/box/sdelete/v1.6.1/sdelete.exe', 'C:\Windows\Temp\sdelete.exe')" <NUL
)

rem cloudbase-init is required at deploy time: it consumes the SolusVM metadata
rem and finishes OOBE. A transient download failure here produced an image that
rem booted to "Windows could not start the installation process". Hardened:
rem force TLS 1.2, retry the download up to 5 times, verify the MSI is >1MB, and
rem after install abort the whole build (exit 1) if cloudbase-init.exe is absent
rem rather than ship a broken image.
powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; $u='https://cloudbase.it/downloads/CloudbaseInitSetup_Stable_x64.msi'; $o='C:\Windows\Temp\CloudbaseInitSetup_Stable_x64.msi'; for($i=1;$i -le 5;$i++){ try { (New-Object System.Net.WebClient).DownloadFile($u,$o); if((Get-Item $o -ErrorAction Stop).Length -gt 1MB){ break } } catch { Write-Host ('cloudbase-init download attempt '+$i+' failed: '+$_.Exception.Message) }; Start-Sleep -Seconds 10 }" <NUL
rem Install silently and never let the installer restart the machine: a restart
rem here would cut off the rest of this script and the build. /norestart only
rem defers a reboot the MSI might ask for; the next reboot (sysprep) completes it.
msiexec /qn /norestart /i C:\Windows\Temp\CloudbaseInitSetup_Stable_x64.msi

if not exist "C:\Program Files\Cloudbase Solutions\Cloudbase-Init\Python\Scripts\cloudbase-init.exe" (
  echo ERROR: cloudbase-init failed to install - aborting build to avoid shipping a broken image.
  exit 1
)

if not exist "C:\Windows\Temp\sdelete.exe" (
	cmd /c ""C:\Program Files\7-Zip\7z.exe" x C:\Windows\Temp\SDelete.zip -oC:\Windows\Temp"
)

copy "A:\cloudbase-init.conf" "C:\Program Files\Cloudbase Solutions\Cloudbase-Init\conf\"
copy "A:\cloudbase-init-unattend.conf" "C:\Program Files\Cloudbase Solutions\Cloudbase-Init\conf\"

msiexec /qb /x C:\Windows\Temp\7z1900-x64.msi

net stop wuauserv
rmdir /S /Q C:\Windows\SoftwareDistribution\Download
mkdir C:\Windows\SoftwareDistribution\Download
net start wuauserv

if "%PACKER_BUILDER_TYPE%" neq "hyperv-iso" (
	cmd /c C:\Windows\Temp\ultradefrag-portable-6.1.0.amd64\udefrag.exe --optimize --repeat C:

	cmd /c %SystemRoot%\System32\reg.exe ADD HKCU\Software\Sysinternals\SDelete /v EulaAccepted /t REG_DWORD /d 1 /f
	cmd /c C:\Windows\Temp\sdelete.exe -q -z C:
)
