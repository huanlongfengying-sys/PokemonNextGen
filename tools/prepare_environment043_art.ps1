param([string]$NativeRoot='D:\PKSA-final\mkxp-z')
$ErrorActionPreference='Stop'
Add-Type -AssemblyName System.Drawing
$root=Join-Path $NativeRoot 'Graphics\Tilesets'
$data=(Resolve-Path (Join-Path $PSScriptRoot '../runtime/ecology/data')).Path
$manifest=@{}
function Write-Asset($id,$img,$source,$crop,$operation){
 $dst=Join-Path $data "$id.png"
 $img.Save($dst,[Drawing.Imaging.ImageFormat]::Png)
 $manifest[$id]=@{source=$source;source_sha256=(Get-FileHash $source).Hash;crop=$crop;operation=$operation;sha256=(Get-FileHash $dst).Hash;width=$img.Width;height=$img.Height}
}
function Crop-Native($id,$src,[int]$x,[int]$y,[int]$w,[int]$h){
 $b=[Drawing.Bitmap]::FromFile($src)
 $c=$b.Clone([Drawing.Rectangle]::new($x,$y,$w,$h),[Drawing.Imaging.PixelFormat]::Format32bppArgb);$b.Dispose()
 $minx=$w;$miny=$h;$maxx=-1;$maxy=-1
 for($i=0;$i -lt $w;$i++){for($j=0;$j -lt $h;$j++){if($c.GetPixel($i,$j).A -gt 0){$minx=[Math]::Min($minx,$i);$miny=[Math]::Min($miny,$j);$maxx=[Math]::Max($maxx,$i);$maxy=[Math]::Max($maxy,$j)}}}
 if($maxx -lt 0){throw "Empty $id"}
 $o=$c.Clone([Drawing.Rectangle]::new($minx,$miny,$maxx-$minx+1,$maxy-$miny+1),[Drawing.Imaging.PixelFormat]::Format32bppArgb);$c.Dispose()
 Write-Asset $id $o $src @(($x+$minx),($y+$miny),$o.Width,$o.Height) 'original alpha crop';$o.Dispose()
}
$n=Join-Path $root 'NH_newforest.png';$f=Join-Path $root 'NH_forest.png'
Crop-Native 'env3_young_oak' $n 0 0 64 96
Crop-Native 'env3_young_pine' $n 64 0 32 96
Crop-Native 'env3_oak' $f 128 992 128 128
Crop-Native 'env3_ancient_oak' $n 128 1024 128 224
Crop-Native 'env3_broadleaf' $n 0 256 96 224
Crop-Native 'env3_pine' $n 0 1024 128 224
Crop-Native 'env3_stump' $n 0 1248 64 64
Crop-Native 'env3_rock' $n 128 672 32 32
Crop-Native 'env3_rock_alt' $n 96 672 32 32
Crop-Native 'env3_grass_low' $n 0 96 32 32
# Local, material-specific mappings sampled from the existing forest sprites.
$palette=@{'003023'='115535';'080A0A'='403828';'101820'='365043';'397E00'='4F9756';'105B2D'='2B7A48';'81A100'='91C366';'122020'='365043';'1A7A3E'='4F9756';'24523B'='2B7A48';'14A02E'='74AF62';'385810'='2B7A48';'389030'='4F9756';'18A068'='74AF62';'66C36A'='74AF62';'4F977A'='4F9756';'75D674'='A6D674';'303B35'='403828';'46544B'='365043';'2B7A70'='2B7A48'}
$ground=@{'70C8A0'='90B67A';'A0E0C0'='B3CE90';'B8E8D0'='C1D8A1';'88D8B8'='A3C68A';'98E0C0'='ACCD90';'88D0B8'='9BC186';'40B088'='72A567';'38A880'='69995F'}
function Remap($c,$mapping){
 $k='{0:X2}{1:X2}{2:X2}' -f $c.R,$c.G,$c.B
 if($mapping.ContainsKey($k)){$rgb=[Convert]::ToInt32($mapping[$k],16);return [Drawing.Color]::FromArgb($c.A,(($rgb -shr 16)-band 255),(($rgb -shr 8)-band 255),($rgb-band 255))}
 return $c
}
function Recolor($id,$from,$mapping,$stripGround=$false){
 $src=Join-Path $data "$from.png";$b=[Drawing.Bitmap]::FromFile($src);$o=[Drawing.Bitmap]::new($b.Width,$b.Height,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
 for($y=0;$y -lt $b.Height;$y++){for($x=0;$x -lt $b.Width;$x++){
 $c=$b.GetPixel($x,$y);$k='{0:X2}{1:X2}{2:X2}' -f $c.R,$c.G,$c.B
 if($stripGround -and $ground.ContainsKey($k)){$c=[Drawing.Color]::Transparent}
 else{$c=Remap $c $mapping}
 $o.SetPixel($x,$y,$c)
 }}
 $b.Dispose();Write-Asset $id $o $src @() 'material-specific palette substitution; preserve fruit colors';$o.Dispose()
}
foreach($p in @('berry','strawberry')){foreach($i in 1..4){Recolor "env3_${p}_$i" "env_${p}_$i" $palette}}
Recolor 'env3_shrub' 'shrub_refuge' $palette
Recolor 'env3_grass' 'tall_grass_refuge' $palette
Recolor 'env3_flower' 'flower' $palette $true
Recolor 'env3_flower_alt' 'flower_alt' $palette $true
# Mature bushes use a real full canopy plus actual native fruit sprites.
# Three stock bands show the difference between nearly picked and full.
# No silhouette or fruit is painted by this script.
foreach($fruit in @('blueberry','strawberry')){
 $base=Join-Path $data 'env3_shrub.png'
 $icon=Join-Path $NativeRoot ("Graphics\Items\DM_CROP_"+$fruit.ToUpper()+".png")
 $b=[Drawing.Bitmap]::FromFile($icon);$x0=$b.Width;$y0=$b.Height;$x1=-1;$y1=-1
 for($y=0;$y -lt $b.Height;$y++){for($x=0;$x -lt $b.Width;$x++){if($b.GetPixel($x,$y).A -gt 0){$x0=[Math]::Min($x0,$x);$y0=[Math]::Min($y0,$y);$x1=[Math]::Max($x1,$x);$y1=[Math]::Max($y1,$y)}}}
 $piece=$b.Clone([Drawing.Rectangle]::new($x0,$y0,$x1-$x0+1,$y1-$y0+1),[Drawing.Imaging.PixelFormat]::Format32bppArgb);$b.Dispose()
 for($band=1;$band -le 3;$band++){
  $b=[Drawing.Bitmap]::FromFile($base);$o=[Drawing.Bitmap]::new($b.Width,$b.Height,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
  $g=[Drawing.Graphics]::FromImage($o);$g.InterpolationMode=[Drawing.Drawing2D.InterpolationMode]::NearestNeighbor;$g.PixelOffsetMode=[Drawing.Drawing2D.PixelOffsetMode]::Half;$g.DrawImageUnscaled($b,0,0);$b.Dispose()
  $spots=@(@(18,24),@(39,18),@(29,31))
  $width=if($fruit -eq 'blueberry'){10}else{12}
  $height=[Math]::Max(1,[int]([double]$width*$piece.Height/$piece.Width))
  for($i=0;$i -lt $band;$i++){ $g.DrawImage($piece,[Drawing.Rectangle]::new([int]($spots[$i][0]-$width/2),[int]($spots[$i][1]-$height/2),$width,$height)) }
  $g.Dispose();$id="env3_bush_${fruit}_$band";Write-Asset $id $o $base @() 'original native shrub with native fruit overlays';$o.Dispose()
  $manifest[$id].fruit_source=$icon;$manifest[$id].fruit_sha256=(Get-FileHash $icon).Hash
 }
 $piece.Dispose()
}
$src=Join-Path $data 'terrain.png';$b=[Drawing.Bitmap]::FromFile($src);$o=[Drawing.Bitmap]::new(64,32,[Drawing.Imaging.PixelFormat]::Format32bppArgb)
for($y=0;$y -lt 32;$y++){for($x=0;$x -lt 64;$x++){$o.SetPixel($x,$y,(Remap ($b.GetPixel($x+32,$y)) $ground))}}
$b.Dispose();Write-Asset 'env3_ground' $o $src @(32,0,64,32) 'ground-only palette substitution';$o.Dispose()
$mask=@{}
foreach($id in @('env3_young_oak','env3_young_pine','env3_oak','env3_ancient_oak','env3_broadleaf','env3_pine')){
 $im=[Drawing.Bitmap]::FromFile((Join-Path $data "$id.png"));$rows=@()
 for($y=0;$y -lt $im.Height;$y++){$row='';for($x=0;$x -lt $im.Width;$x++){$p=$im.GetPixel($x,$y);$row+= $(if($p.A -gt 100 -and $p.G -gt $p.R -and $p.G -gt $p.B){'1'}else{'0'})};$rows+=$row}
 $mask[$id]=@{width=$im.Width;height=$im.Height;rows=$rows};$im.Dispose()
}
[IO.File]::WriteAllText((Join-Path $data 'environment043_masks.json'),($mask|ConvertTo-Json -Depth 7 -Compress),[Text.UTF8Encoding]::new($false))
[IO.File]::WriteAllText((Join-Path $data 'environment043_manifest.json'),($manifest|ConvertTo-Json -Depth 7),[Text.UTF8Encoding]::new($false))
$manifest.GetEnumerator()|Sort Name|ForEach-Object{Write-Output "$($_.Name) $($_.Value.width)x$($_.Value.height)"}
