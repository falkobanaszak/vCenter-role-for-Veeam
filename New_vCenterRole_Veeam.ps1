<#
.SYNOPSIS
    New_vCenterRole_Veeam.ps1 - PowerShell Script to create a new vCenter Role with all the required permission for Veeam Backup & Replication.
.DESCRIPTION
    This script is used to create a new role on your vCenter server or on a standalone ESXi host.
    The newly created role will be filled with the needed permissions for using it with Veeam Backup & Replication
    The permissions are based on the Veeam Help Center Cumulative Permissions and can be found here: https://helpcenter.veeam.com/docs/vbr/permissions/cumulativepermissions.html
.OUTPUTS
    Results are printed to the console.
.NOTES
    Author        Falko Banaszak, https://virtualhome.blog, Twitter: @Falko_Banaszak
    Contributor   Dean Lewis, https://veducate.co.uk, Twitter: @SaintDLE
    Contributor   Rasmus Haslund, https://rasmushaslund.com, X: @haslund
    Contributor   infime-it, https://github.com/infime-it (standalone ESXi support, PR #9)

    Change Log    V1.00, 21/04/2020 - Initial version: Creates a new vCenter role with privileges required for Veeam Backup & Replication operations
    Change Log    V2.00, 06/08/2021 - Second version: Updated the script to use the Veeam Backup & Replication Version 11 cumulative privileges
    Change Log    V2.01, 07/10/2021 - Second version revision: Add missing "VirtualMachine.Config.Annotation"
    Change Log    V3.00, 07/15/2023 - Updated code for better error handling, added ability to check if role exists and add missing permissions to existing role, added ability to add user to new role
    Change Log    V4.00, 07/07/2026 - Updated to VBR v13 cumulative permissions (added Cryptographer.RegisterVM, Resource.EditPool,
                                       StorageProfile.Apply/ViewPermissions, VirtualMachine.Inventory.CreateFromExisting);
                                       load PowerCLI as a module for PowerShell 5.1/7 support, detected via VMware.VimAutomation.Core
                                       so both VCF.PowerCLI and the legacy VMware.PowerCLI work; resolve privileges in bulk with
                                       per-ID fallback; hardened error handling around connect, role creation and permission
                                       assignment; disconnect only the session the script opened; fixed exit codes and messaging
    Change Log    V4.10, 17/12/2026 - Added Sessions.ValidateSession (VBR 13.2 file-level restore over VIX); standalone ESXi
                                       host support (auto-detected, local account creation, root-level permission); existing-role
                                       check now compares only privileges that exist on the connected server

.LICENSE
    MIT License
    Copyright (c) 2019 Falko Banaszak
    Permission is hereby granted, free of charge, to any person obtaining a copy
    of this software and associated documentation files (the "Software"), to deal
    in the Software without restriction, including without limitation the rights
    to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
    copies of the Software, and to permit persons to whom the Software is
    furnished to do so, subject to the following conditions:
    The above copyright notice and this permission notice shall be included in all
    copies or substantial portions of the Software.
    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
    IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
    FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
    AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
    LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
    SOFTWARE.
#>

#Requires -Version 5.1

# Here are all necessary and cumulative vCenter Privileges needed for all operations of Veeam Backup & Replication V13.
# Note: some privilege IDs only exist on specific vSphere versions or only on vCenter (see inline comments). The script
# resolves each privilege individually and skips any that do not exist on the connected vCenter or standalone ESXi host,
# so an unsupported ID is a warning, not a fatal error. A standalone ESXi host uses the same list.
$VeeamPrivileges = @(
'Cryptographer.Access',
'Cryptographer.AddDisk',
'Cryptographer.Encrypt',
'Cryptographer.EncryptNew',
'Cryptographer.Migrate',
'Cryptographer.RegisterVM',
'DVPortgroup.Create',
'DVPortgroup.Delete',
'DVPortgroup.Modify',
'Datastore.AllocateSpace',
'Datastore.Browse',
'Datastore.Config',
'Datastore.DeleteFile',
'Datastore.FileManagement',
'Extension.Register',
'Extension.Unregister',
'Folder.Create',
'Folder.Delete',
'Global.Diagnostics',
'Global.DisableMethods',
'Global.EnableMethods',
'Global.Licenses',
'Global.LogEvent',
'Global.ManageCustomFields',
'Global.SetCustomField',
'Global.Settings',
'Host.Config.AdvancedConfig',
'Host.Config.Maintenance',
'Host.Config.Network',
'Host.Config.Patch',
'Host.Config.Storage',
'InventoryService.Tagging.AttachTag',
'InventoryService.Tagging.ObjectAttachable',
'Network.Assign',
'Network.Config',
'Resource.AssignVMToPool',
'Resource.ColdMigrate',
'Resource.CreatePool',
'Resource.DeletePool',
'Resource.EditPool',
'Resource.HotMigrate',
'Sessions.ValidateSession',        # Veeam 13.2 file-level restore over VIX
'StoragePod.Config',
'StorageProfile.Apply',            # vSphere 8.x and later
'StorageProfile.Update',
'StorageProfile.View',
'StorageProfile.ViewPermissions',  # vSphere 8.x and later (VMware Cloud on AWS only)
'System.Anonymous',
'System.Read',
'System.View',
'VApp.AssignResourcePool',
'VApp.AssignVM',
'VApp.Unregister',
'VirtualMachine.Config.AddExistingDisk',
'VirtualMachine.Config.AddNewDisk',
'VirtualMachine.Config.AddRemoveDevice',
'VirtualMachine.Config.AdvancedConfig',
'VirtualMachine.Config.Annotation',
'VirtualMachine.Config.ChangeTracking',
'VirtualMachine.Config.DiskExtend',
'VirtualMachine.Config.DiskLease',
'VirtualMachine.Config.EditDevice',
'VirtualMachine.Config.RawDevice',
'VirtualMachine.Config.RemoveDisk',
'VirtualMachine.Config.Rename',
'VirtualMachine.Config.Resource',
'VirtualMachine.Config.Settings',
'VirtualMachine.GuestOperations.Execute',
'VirtualMachine.GuestOperations.Modify',
'VirtualMachine.GuestOperations.Query',
'VirtualMachine.Interact.ConsoleInteract',
'VirtualMachine.Interact.DeviceConnection',
'VirtualMachine.Interact.GuestControl',
'VirtualMachine.Interact.PowerOff',
'VirtualMachine.Interact.PowerOn',
'VirtualMachine.Interact.SetCDMedia',
'VirtualMachine.Interact.SetFloppyMedia',
'VirtualMachine.Interact.Suspend',
'VirtualMachine.Inventory.Create',
'VirtualMachine.Inventory.CreateFromExisting',  # vSphere 9.x and later
'VirtualMachine.Inventory.Delete',
'VirtualMachine.Inventory.Register',
'VirtualMachine.Inventory.Unregister',
'VirtualMachine.Inventory.Move',
'VirtualMachine.Provisioning.DiskRandomAccess',
'VirtualMachine.Provisioning.DiskRandomRead',
'VirtualMachine.Provisioning.GetVmFiles',
'VirtualMachine.Provisioning.MarkAsTemplate',
'VirtualMachine.Provisioning.MarkAsVM',
'VirtualMachine.Provisioning.PutVmFiles',
'VirtualMachine.State.CreateSnapshot',
'VirtualMachine.State.RemoveSnapshot',
'VirtualMachine.State.RenameSnapshot',
'VirtualMachine.State.RevertToSnapshot')

# Resolve a list of privilege IDs into privilege objects. Tries a single bulk lookup first (fast); if that
# fails because one or more IDs do not exist on this vCenter (e.g. version-specific privileges), it falls back
# to resolving each ID individually and skips the missing ones with a warning.
function Resolve-VeeamPrivilege {
    param(
        [Parameter(Mandatory = $true)][string[]]$Ids,
        [Parameter(Mandatory = $true)]$Server
    )

    try {
        return Get-VIPrivilege -Id $Ids -Server $Server -ErrorAction Stop
    }
    catch {
        Write-Warning "Some privileges could not be resolved in bulk; falling back to individual resolution."
        $resolved = foreach ($id in $Ids) {
            try {
                Get-VIPrivilege -Id $id -Server $Server -ErrorAction Stop
            }
            catch {
                Write-Warning "Privilege not available on this server, skipping: $id"
            }
        }
        return $resolved
    }
}

# Load VMware PowerCLI (module-based; PSSnapins are no longer supported in modern PowerCLI / PowerShell 7).
# The meta-module was renamed VMware.PowerCLI -> VCF.PowerCLI (VCF PowerCLI 9.0+, 2025). Both provide the
# VMware.VimAutomation.Core module used below, so we check/import that directly rather than the meta-module name.
if (-not (Get-Module -ListAvailable -Name VMware.VimAutomation.Core)) {
    Write-Host "Error: VMware PowerCLI is not installed. Install it with: Install-Module VCF.PowerCLI -Scope CurrentUser (or the legacy VMware.PowerCLI)." -ForegroundColor Red
    exit 1
}
try {
    Import-Module VMware.VimAutomation.Core -ErrorAction Stop
}
catch {
    Write-Host "Error: Could not load VMware PowerCLI. $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# Ignore invalid certificates for this session only (does not persist to the user's PowerCLI configuration)
Set-PowerCLIConfiguration -InvalidCertificateAction Ignore -Scope Session -Confirm:$false | Out-Null

# Get the vCenter Server Name to connect to
$vCenterServer = (Read-Host "Enter vCenter Server or standalone ESXi host name (DNS with FQDN or IP address)").Trim()
if ([string]::IsNullOrWhiteSpace($vCenterServer)) {
    Write-Host "Error: vCenter Server host name cannot be empty." -ForegroundColor Red
    exit 1
}

# Get User to connect to vCenter Server
$vCenterUser = (Read-Host "Enter your user name (vCenter: DOMAIN\User or user@domain.com, ESXi: root or a local admin)").Trim()
if ([string]::IsNullOrWhiteSpace($vCenterUser)) {
    Write-Host "Error: User name cannot be empty." -ForegroundColor Red
    exit 1
}

# Get Password to connect to the vCenter Server
$vCenterUserPassword = Read-Host "Enter your password (no worries it is a secure string)" -AsSecureString:$true

# Collect username and password as credentials
$Credentials = New-Object System.Management.Automation.PSCredential -ArgumentList $vCenterUser, $vCenterUserPassword

# Connect to the vCenter Server with collected credentials (capture the connection object so we only
# disconnect the session this script opened, leaving any pre-existing connections intact)
$viConnection = $null
try {
    $viConnection = Connect-VIServer -Server $vCenterServer -Credential $Credentials -ErrorAction Stop
}
catch {
    Write-Host "Error: Could not connect to vCenter server $vCenterServer. $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
Write-Host "Connected to your vCenter server $vCenterServer" -ForegroundColor Green

# Detect whether we are talking to vCenter (vpx) or a standalone ESXi host (embeddedEsx)
$isEsxi = $false
switch ($viConnection.ProductLine) {
    'vpx'         { $isEsxi = $false }
    'embeddedEsx' {
        $isEsxi = $true
        Write-Host "$vCenterServer is a standalone ESXi host; privileges that only exist on vCenter will be skipped." -ForegroundColor Yellow
    }
    default {
        Write-Host "Error: $vCenterServer is neither a vCenter Server nor a standalone ESXi host (product line: $($viConnection.ProductLine))." -ForegroundColor Red
        Disconnect-VIServer -Server $viConnection -Confirm:$false -ErrorAction SilentlyContinue
        exit 1
    }
}

# Everything from here on runs against a live connection - wrap in try/finally so the session is always closed
$completedSuccessfully = $false
try {
    # Provide a name for your new role
    $NewRole = (Read-Host "Enter your desired name for the new vCenter role").Trim()
    if ([string]::IsNullOrWhiteSpace($NewRole)) {
        Write-Host "Error: Role name cannot be empty." -ForegroundColor Red
        exit 1
    }

    # Check if the role already exists
    $existingRole = Get-VIRole -Name $NewRole -Server $viConnection -ErrorAction SilentlyContinue
    if ($existingRole) {
        Write-Host "A role with the name $NewRole already exists." -ForegroundColor Yellow

        # Get the current privileges of the role
        $currentPrivileges = $existingRole.PrivilegeList | Sort-Object

        # Compare the current privileges with the required privileges that exist on this server, so IDs the
        # server does not offer (vCenter-only on ESXi, VMC-only on-prem) are not reported as missing on every run
        $availablePrivileges = @(Resolve-VeeamPrivilege -Ids $VeeamPrivileges -Server $viConnection)
        $missingPrivileges = @($availablePrivileges | Where-Object { $_.Id -notin $currentPrivileges })

        if ($missingPrivileges.Count -gt 0) {
            Write-Host "The role $NewRole is missing the following privileges:" -ForegroundColor Yellow
            Write-Host (($missingPrivileges | ForEach-Object { $_.Id }) -join "`n")

            # Ask the user whether they want to add the missing privileges
            $choice = Read-Host "Do you want to add the missing privileges to the role $NewRole? (yes/no)"
            if ($choice -eq "yes") {
                # Add ONLY the missing (already resolved) privileges to the role
                try {
                    Set-VIRole -Role $existingRole -AddPrivilege $missingPrivileges -ErrorAction Stop | Out-Null
                    Write-Host "The missing privileges have been added to the role $NewRole." -ForegroundColor Green
                }
                catch {
                    Write-Host "Error: Could not add privileges to the role $NewRole. $($_.Exception.Message)" -ForegroundColor Red
                }
            }
            else {
                Write-Host "The missing privileges have not been added to the role $NewRole." -ForegroundColor Yellow
            }
        }
        else {
            Write-Host "The role $NewRole already has all the required privileges." -ForegroundColor Green
        }
    }
    else {
        Write-Host "Thanks, your new vCenter role will be named $NewRole" -ForegroundColor Green

        # Creating the new role with the needed permissions
        $privilegesToSet = Resolve-VeeamPrivilege -Ids $VeeamPrivileges -Server $viConnection
        if (-not $privilegesToSet) {
            Write-Host "Error: No required privileges could be resolved on this vCenter; the role was not created." -ForegroundColor Red
            exit 1
        }
        try {
            New-VIRole -Name $NewRole -Privilege $privilegesToSet -Server $viConnection -ErrorAction Stop | Out-Null
        }
        catch {
            Write-Host "Error: Could not create the role $NewRole. $($_.Exception.Message)" -ForegroundColor Red
            exit 1
        }
        Write-Host "Your new vCenter role has been created, here it is:" -ForegroundColor Green
        Get-VIRole -Name $NewRole -Server $viConnection | Select-Object Description, PrivilegeList, Server, Name | Format-List

        # Ask if a user should be assigned to the role
        $assignUser = Read-Host "Do you want to assign a user to the role $NewRole? This will be added at the root level of the server. (yes/no)"
        if ($assignUser -eq "yes") {
            # Get the user information
            if ($isEsxi) {
                $userName = (Read-Host "Enter the local ESXi user name (for example svc-veeam)").Trim()
            }
            else {
                $userName = (Read-Host "Enter the user name (DOMAIN\User or user@domain.com)").Trim()
            }
            $userReady = $true
            if ([string]::IsNullOrWhiteSpace($userName)) {
                Write-Host "Error: User name cannot be empty; no permission was assigned." -ForegroundColor Red
                $userReady = $false
            }
            elseif ($isEsxi -and -not (Get-VMHostAccount -Id $userName -Server $viConnection -ErrorAction SilentlyContinue)) {
                # Standalone ESXi: offer to create the local account if it does not exist yet
                $createUser = Read-Host "The local user $userName does not exist on $vCenterServer. Create it now? (yes/no)"
                if ($createUser -eq "yes") {
                    $userPassword = Read-Host "Enter a password for $userName (must meet the ESXi password policy)" -AsSecureString:$true
                    try {
                        # New-VMHostAccount only accepts a plain-text password; keep it in memory for this call only
                        $plainPassword = [System.Net.NetworkCredential]::new('', $userPassword).Password
                        New-VMHostAccount -Id $userName -Password $plainPassword -Description 'Veeam Backup & Replication service account' -Server $viConnection -ErrorAction Stop | Out-Null
                        Write-Host "The local user $userName has been created." -ForegroundColor Green
                    }
                    catch {
                        Write-Host "Error: Could not create the local user $userName. $($_.Exception.Message)" -ForegroundColor Red
                        $userReady = $false
                    }
                    finally {
                        $plainPassword = $null
                    }
                }
                else {
                    Write-Host "No permission was assigned; create the user and re-run the script to assign it." -ForegroundColor Yellow
                    $userReady = $false
                }
            }

            if ($userReady) {
                # Locate the root of the inventory - there should be exactly one
                if ($isEsxi) {
                    # On a standalone ESXi host the root folder is ha-folder-root; take it from the ServiceInstance
                    $serviceInstance = Get-View ServiceInstance -Server $viConnection
                    $rootFolder = Get-VIObjectByVIView -MORef $serviceInstance.Content.RootFolder -Server $viConnection -ErrorAction SilentlyContinue
                }
                else {
                    # vCenter root (Datacenters folder)
                    $rootFolder = Get-Folder "Datacenters" -Type Datacenter -Server $viConnection -ErrorAction SilentlyContinue | Where-Object { $null -eq $_.ParentId }
                }
                if (-not $rootFolder -or @($rootFolder).Count -ne 1) {
                    Write-Host "Error: Could not unambiguously locate the root folder; no permission was assigned." -ForegroundColor Red
                }
                else {
                    # Assign the user to the role
                    try {
                        New-VIPermission -Entity $rootFolder -Principal $userName -Role $NewRole -Server $viConnection -Propagate:$true -ErrorAction Stop | Out-Null
                        Write-Host "The user $userName has been assigned to the role $NewRole." -ForegroundColor Green
                    }
                    catch {
                        Write-Host "Error: Could not assign user $userName to the role $NewRole. $($_.Exception.Message)" -ForegroundColor Red
                    }
                }
            }
        }
    }

    # All work completed without a fatal error
    $completedSuccessfully = $true
}
finally {
    # Disconnect only the session this script opened; leave any pre-existing connections intact
    if ($viConnection) {
        Disconnect-VIServer -Server $viConnection -Confirm:$false -ErrorAction SilentlyContinue
        if ($completedSuccessfully) {
            Write-Host "Disconnected from your vCenter Server $vCenterServer - have a Veeamazing day :)" -ForegroundColor Green
        }
        else {
            Write-Host "Disconnected from your vCenter Server $vCenterServer." -ForegroundColor Yellow
        }
    }
}
