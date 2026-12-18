<#
.SYNOPSIS
PowerShell runner for standalone skill repository ops-redis-caching-queue-tuning.
#>
[CmdletBinding()]
param(
    [ValidateSet('Info', 'Checklist', 'Template', 'Validate', 'InstallLocal')]
    [string]$Mode = 'Info',
    [string]$Path = '',
    [string]$TargetDir = '.agents/skills/ops-redis-caching-queue-tuning'
)

$ErrorActionPreference = 'Stop'
$SkillId = '439'
$SkillSlug = 'ops-redis-caching-queue-tuning'
$RepoUrl = 'https://github.com/vbc-official/ops-redis-caching-queue-tuning.git'

$RequiredInputs = @(
    @{ Field = 'Mục đích sử dụng Redis'; Detail = 'Dùng làm Cache, Session Store, Rate Limiter, hay Job Queue (BullMQ/Sidekiq/Celery).' },
    @{ Field = 'Dung lượng RAM cấp cho Redis'; Detail = 'Ngân sách RAM tối đa (maxmemory) trên VPS/Cluster.' },
    @{ Field = 'Yêu cầu độ bền dữ liệu'; Detail = 'Có chấp nhận mất cache khi restart không, hay bắt buộc lưu job queue xuống đĩa (AOF)?' },
    @{ Field = 'Chính sách bảo mật mạng'; Detail = 'Mật khẩu requirepass/ACL và binding IP nội bộ.' }
)
$Checklist = @(
    'Cấu hình redis.conf tách biệt chính sách cho Cache (allkeys-lru) và Queue (noeviction + AOF).',
    'Cổng 6379 chỉ lắng nghe nội bộ và có xác thực mật khẩu mạnh.',
    'Cấu hình BullMQ có đầy đủ removeOnComplete, removeOnFail và chính sách retry/backoff.',
    'Giám sát được used_memory và Cache Hit Ratio trên hệ thống tracking.'
)

switch ($Mode) {
    'Info' {
        [PSCustomObject]@{
            Id = $SkillId
            Slug = $SkillSlug
            Title = 'Tối ưu Redis Caching, chính sách Eviction và hàng đợi BullMQ'
            Category = 'Hạ tầng Cloud, VPS, DevOps & SecOps'
            RequiredInputs = $RequiredInputs.Count
            ChecklistItems = $Checklist.Count
            CloneCommand = "git clone $RepoUrl $TargetDir"
        } | Format-List
    }
    'Checklist' {
        for ($i = 0; $i -lt $Checklist.Count; $i++) {
            Write-Output ("{0}. [ ] {1}" -f ($i + 1), $Checklist[$i])
        }
    }
    'Template' {
        $outPath = if ($Path) { $Path } else { "$SkillSlug-input.json" }
        $tpl = [ordered]@{}
        foreach ($item in $RequiredInputs) { $tpl[$item.Field] = '' }
        $tpl | ConvertTo-Json -Depth 4 | Set-Content -Path $outPath -Encoding UTF8
        Write-Output "Created template at $outPath"
    }
    'Validate' {
        if (-not $Path -or -not (Test-Path $Path)) { throw "Provide an existing JSON file via -Path." }
        $payload = Get-Content -Path $Path -Raw -Encoding UTF8 | ConvertFrom-Json
        $missing = @()
        $present = @()
        foreach ($item in $RequiredInputs) {
            $f = $item.Field
            $val = $payload.$f
            if ($null -eq $val -or [string]::IsNullOrWhiteSpace([string]$val)) { $missing += $f } else { $present += $f }
        }
        [PSCustomObject]@{ Skill = $SkillSlug; Ready = ($missing.Count -eq 0); Present = $present; Missing = $missing } | ConvertTo-Json -Depth 4
        if ($missing.Count -gt 0) { exit 2 }
    }
    'InstallLocal' {
        git clone $RepoUrl $TargetDir
    }
}
