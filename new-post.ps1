$ErrorActionPreference = 'Stop'

function Read-PostList($prompt) {
    $items = (Read-Host "$prompt（逗号分隔）") -split '[,，]' |
        ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique
    ConvertTo-Json -InputObject @($items) -Compress
}

do { $title = (Read-Host '文章标题').Trim() } until ($title)
do {
    $slug = (Read-Host '网址短名 slug（中英文、数字、短横线或下划线）').Trim()
} until ($slug -match '^[\p{L}\p{N}][\p{L}\p{N}_-]*$' -and $slug -notmatch '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$')

$folder = Join-Path $PSScriptRoot "content/post/$slug"
if (Test-Path -LiteralPath $folder) { throw "目录已存在，请换一个 slug：$folder" }

$description = (Read-Host '简介（可留空）').Trim()
$image = (Read-Host '封面文件名（留空无封面）').Trim()
$categories = Read-PostList '分类'
$tags = Read-PostList '标签'
$draft = if ((Read-Host '保存为草稿？[Y/n]').Trim() -match '^(n|no|否)$') { 'false' } else { 'true' }

# JSON 引号和数组也符合 YAML 语法，可安全处理冒号、引号等字符。
$content = @"
---
title: $(ConvertTo-Json -InputObject $title)
description: $(ConvertTo-Json -InputObject $description)
date: $(Get-Date -Format 'yyyy-MM-ddTHH:mm:sszzz')
image: $(ConvertTo-Json -InputObject $image)
categories: $categories
tags: $tags
draft: $draft
weight: 1
slug: "$slug"
---

"@

New-Item -ItemType Directory -Path $folder | Out-Null
$file = Join-Path $folder 'index.md'
[System.IO.File]::WriteAllText($file, $content + [Environment]::NewLine)
Write-Host "已创建 $file"