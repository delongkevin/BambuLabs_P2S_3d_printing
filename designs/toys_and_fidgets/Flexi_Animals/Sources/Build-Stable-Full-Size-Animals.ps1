param(
    [string]$OutputRoot = (Join-Path $PSScriptRoot 'Full-Size-Stable')
)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.IO.Compression.FileSystem
Add-Type -AssemblyName System.IO.Compression

$template = Join-Path $PSScriptRoot 'Five_Flexi_Animals_0.4mm_Clearance_P2S_0.4nozzle_PLA.3mf'
if (-not (Test-Path -LiteralPath $template -PathType Leaf)) {
    throw "Missing source project: $template"
}

$animals = @(
    @{ Name = 'Dog';     ObjectId = '6'  },
    @{ Name = 'Snake';   ObjectId = '9'  },
    @{ Name = 'Panda';   ObjectId = '3'  },
    @{ Name = 'Dolphin'; ObjectId = '12' },
    @{ Name = 'Cat';     ObjectId = '15' }
)

$materials = @(
    @{
        Name = 'PLA-Plus'
        Type = 'PLA'
        Profile = 'Bambu PLA Basic @BBL P2S'
        SettingsId = 'Stable Full-Size PLA+ @BBL P2S'
        Nozzle = '225'
        Bed = '55'
        Density = '1.24'
        FanMin = '35'
        FanMax = '80'
        CloseFanLayers = '1'
        VolumetricSpeed = '18'
        Retraction = '0.8'
        RetractionSpeed = '35'
        DeretractionSpeed = '30'
        OuterSpeed = '55'
        InnerSpeed = '85'
        SparseSpeed = '110'
        InitialSpeed = '20'
        InitialInfillSpeed = '25'
        TravelSpeed = '150'
    },
    @{
        Name = 'PETG'
        Type = 'PETG'
        Profile = 'Generic PETG @BBL P2S'
        SettingsId = 'Stable Full-Size PETG @BBL P2S'
        Nozzle = '245'
        Bed = '70'
        Density = '1.27'
        FanMin = '20'
        FanMax = '45'
        CloseFanLayers = '3'
        VolumetricSpeed = '12'
        Retraction = '0.8'
        RetractionSpeed = '30'
        DeretractionSpeed = '25'
        OuterSpeed = '40'
        InnerSpeed = '60'
        SparseSpeed = '80'
        InitialSpeed = '15'
        InitialInfillSpeed = '20'
        TravelSpeed = '120'
    }
)

function Update-ProjectXml([byte[]]$Bytes, [string]$SelectedId, [string]$PlateName) {
    $document = [xml][Text.Encoding]::UTF8.GetString($Bytes)
    $namespace = New-Object Xml.XmlNamespaceManager($document.NameTable)
    $namespace.AddNamespace('m', 'http://schemas.microsoft.com/3dmanufacturing/core/2015/02')
    $build = $document.SelectSingleNode('/m:model/m:build', $namespace)
    if (-not $SelectedId) {
        foreach ($item in @($build.SelectNodes('m:item', $namespace))) {
            $transform = @($item.transform -split ' ')
            $transform[9] = ([double]$transform[9] + 6).ToString([Globalization.CultureInfo]::InvariantCulture)
            $transform[10] = ([double]$transform[10] - 6).ToString([Globalization.CultureInfo]::InvariantCulture)
            $item.transform = $transform -join ' '
        }
        return [Text.Encoding]::UTF8.GetBytes($document.OuterXml)
    }
    foreach ($item in @($build.SelectNodes('m:item', $namespace))) {
        if ($item.objectid -ne $SelectedId) {
            $null = $item.ParentNode.RemoveChild($item)
        } else {
            $item.transform = '1 0 0 0 1 0 0 0 1 128 128 0'
        }
    }
    return [Text.Encoding]::UTF8.GetBytes($document.OuterXml)
}

function Update-ModelSettings([byte[]]$Bytes, [string[]]$SelectedIds, [string]$PlateName) {
    $document = [xml][Text.Encoding]::UTF8.GetString($Bytes)
    $plate = $document.SelectSingleNode('/config/plate')
    ($plate.SelectSingleNode("metadata[@key='plater_name']")).value = $PlateName
    foreach ($instance in @($plate.SelectNodes('model_instance'))) {
        $id = $instance.SelectSingleNode("metadata[@key='object_id']").value
        if ($SelectedIds -notcontains $id) {
            $null = $instance.ParentNode.RemoveChild($instance)
        }
    }
    $assemble = $document.SelectSingleNode('/config/assemble')
    if ($assemble) {
        $null = $assemble.ParentNode.RemoveChild($assemble)
    }
    return [Text.Encoding]::UTF8.GetBytes($document.OuterXml)
}

function Update-Settings([string]$Json, $Material, [string]$PlateName) {
    $settings = $Json | ConvertFrom-Json
    $settings.filament_type = @($Material.Type)
    $settings.filament_settings_id = @($Material.SettingsId)
    $settings.default_filament_profile = $Material.Profile
    $settings.filament_vendor = 'User spool'
    $settings.print_settings_id = "Stable Full-Size Flex 3-Wall $($Material.Name)"
    $settings.default_print_profile = "Stable Full-Size Flex 3-Wall $($Material.Name)"
    $settings.filament_density = @($Material.Density)
    $settings.nozzle_temperature = @($Material.Nozzle, $Material.Nozzle, $Material.Nozzle)
    $settings.nozzle_temperature_initial_layer = @($Material.Nozzle, $Material.Nozzle, $Material.Nozzle)
    $settings.textured_plate_temp = @($Material.Bed)
    $settings.textured_plate_temp_initial_layer = @($Material.Bed)
    $settings.fan_min_speed = @($Material.FanMin)
    $settings.fan_max_speed = @($Material.FanMax)
    $settings.close_fan_the_first_x_layers = @($Material.CloseFanLayers)
    $settings.filament_max_volumetric_speed = @($Material.VolumetricSpeed)
    $settings.filament_retraction_length = @($Material.Retraction)
    $settings.filament_retraction_speed = @($Material.RetractionSpeed)
    $settings.filament_deretraction_speed = @($Material.DeretractionSpeed)
    $settings.layer_height = '0.2'
    $settings.initial_layer_print_height = '0.2'
    $settings.wall_loops = '3'
    $settings.top_shell_layers = '5'
    $settings.bottom_shell_layers = '5'
    $settings.sparse_infill_density = '20%'
    $settings.sparse_infill_pattern = 'gyroid'
    $settings.outer_wall_speed = $Material.OuterSpeed
    $settings.inner_wall_speed = $Material.InnerSpeed
    $settings.sparse_infill_speed = $Material.SparseSpeed
    $settings.initial_layer_speed = $Material.InitialSpeed
    $settings.initial_layer_infill_speed = $Material.InitialInfillSpeed
    $settings.travel_speed = $Material.TravelSpeed
    $settings.brim_type = 'outer_only'
    $settings.brim_width = if ($PlateName -like '05_*') { '2' } else { '5' }
    $settings.brim_object_gap = '0.1'
    $settings.enable_support = '1'
    $settings.enable_prime_tower = '0'
    $settings | Add-Member -NotePropertyName notes -NotePropertyValue "Stable full-size flex-toy project; 0.402 mm minimum source joint clearance; $PlateName" -Force
    return $settings | ConvertTo-Json -Depth 40
}

function Write-ZipEntry($Archive, [string]$Path, [byte[]]$Bytes) {
    $entry = $Archive.GetEntry($Path)
    if ($entry) {
        $entry.Delete()
    }
    $entry = $Archive.CreateEntry($Path)
    $stream = $entry.Open()
    try {
        $stream.Write($Bytes, 0, $Bytes.Length)
    } finally {
        $stream.Dispose()
    }
}

function Copy-And-UpdateProject([string]$Destination, $Material, [string]$SelectedId, [string]$PlateName) {
    $directory = Split-Path -Parent $Destination
    $null = New-Item -ItemType Directory -Path $directory -Force
    Copy-Item -LiteralPath $template -Destination $Destination -Force

    $archive = [IO.Compression.ZipFile]::Open($Destination, [IO.Compression.ZipArchiveMode]::Update)
    try {
        function Read-Bytes($Path) {
            $entry = $archive.GetEntry($Path)
            $memory = New-Object IO.MemoryStream
            $source = $entry.Open()
            try {
                $source.CopyTo($memory)
                return $memory.ToArray()
            } finally {
                $source.Dispose()
                $memory.Dispose()
            }
        }

        $model = Read-Bytes '3D/3dmodel.model'
        $model = Update-ProjectXml $model $SelectedId $PlateName
        Write-ZipEntry $archive '3D/3dmodel.model' $model

        $modelSettings = Read-Bytes 'Metadata/model_settings.config'
        $ids = if ($SelectedId) { @($SelectedId) } else { @($animals | ForEach-Object { $_.ObjectId }) }
        $modelSettings = Update-ModelSettings $modelSettings $ids $PlateName
        Write-ZipEntry $archive 'Metadata/model_settings.config' $modelSettings

        $settings = Read-Bytes 'Metadata/project_settings.config'
        $settings = [Text.Encoding]::UTF8.GetBytes((Update-Settings ([Text.Encoding]::UTF8.GetString($settings)) $Material $PlateName))
        Write-ZipEntry $archive 'Metadata/project_settings.config' $settings
    } finally {
        $archive.Dispose()
    }
}

$null = New-Item -ItemType Directory -Path $OutputRoot -Force
foreach ($material in $materials) {
    foreach ($animal in $animals) {
        $baseName = "$($animal.Name)_100pct_0.4mm_Clearance_P2S_0.4nozzle_0.2mm_$($material.Name)"
        $destination = Join-Path $OutputRoot "$($animal.Name)\$($material.Name)\$baseName.3mf"
        Copy-And-UpdateProject $destination $material $animal.ObjectId $baseName
        Write-Output "Created $destination"
    }

    $plateName = "05_Full-Size_Flexi_Animals_Stable_P2S_0.4nozzle_0.2mm_$($material.Name)"
    $platePath = Join-Path $OutputRoot "20-Count-Batch\$($material.Name)\$plateName.3mf"
    Copy-And-UpdateProject $platePath $material '' $plateName
    Write-Output "Created $platePath"
}
