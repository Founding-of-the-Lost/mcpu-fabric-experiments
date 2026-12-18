param([string]$Port,[ValidateRange(0,31)][int]$Shift=10,[switch]$SelfTest)
$ErrorActionPreference='Stop'
function Read-McpuPacket([byte[]]$Frame){
 if($Frame.Length -ne 33){throw 'Expected 33-byte packet'}
 [byte]$checksum=0
 for($i=0;$i -lt 32;$i++){$checksum=$checksum -bxor $Frame[$i]}
 if($checksum -ne $Frame[32]){throw 'Packet checksum failed'}
 if($Frame[0] -ne 0x4d -or $Frame[1] -ne 0x43 -or $Frame[2] -ne 1){throw 'Unknown packet format'}
 [pscustomobject]@{Bypass=($Frame[3] -band 1);Cycles=[BitConverter]::ToUInt64($Frame,4);Accepted=[BitConverter]::ToUInt64($Frame,12);Forwarded=[BitConverter]::ToUInt64($Frame,20);Shift=$Frame[28];LastChanged=$Frame[29]}
}
if($SelfTest){
 [byte[]]$frame=New-Object byte[] 33
 $frame[0]=0x4d;$frame[1]=0x43;$frame[2]=1;$frame[28]=10
 [BitConverter]::GetBytes([uint64]65536).CopyTo($frame,4)
 [BitConverter]::GetBytes([uint64]524288).CopyTo($frame,12)
 [BitConverter]::GetBytes([uint64]512).CopyTo($frame,20)
 for($i=0;$i -lt 32;$i++){$frame[32]=$frame[32] -bxor $frame[$i]}
 $parsed=Read-McpuPacket $frame
 if($parsed.Forwarded -ne 512 -or $parsed.Accepted -ne 524288 -or $parsed.Cycles -ne 65536){throw 'Parser regression failed'}
 $frame[5]=$frame[5] -bxor 1
 $rejected=$false;try{Read-McpuPacket $frame | Out-Null}catch{$rejected=$true}
 if(!$rejected){throw 'Corrupt packet was accepted'}
 'PASS: UART packet parser and corrupt-frame rejection';return
}
if(!$Port){throw 'Specify -Port COMn after connecting the UART cable. Use -SelfTest for offline validation.'}
$serial=[IO.Ports.SerialPort]::new($Port,115200,[IO.Ports.Parity]::None,8,[IO.Ports.StopBits]::One)
$serial.ReadTimeout=3000;$serial.WriteTimeout=3000
try{
 $serial.Open();Start-Sleep -Milliseconds 50
 foreach($mode in 0,1,2){
  $serial.DiscardInBuffer()
  [byte[]]$commands=@(0,$(if($mode -eq 0){3}else{2}),$(if($mode -eq 2){0x22}else{0x20}),(0x80 -bor $Shift),1)
  foreach($command in $commands){$serial.Write([byte[]]@($command),0,1);Start-Sleep -Milliseconds 2}
  [byte[]]$frame=New-Object byte[] 33
  $received=0
  while($received -lt 33){$received+=$serial.Read($frame,$received,33-$received)}
  $result=Read-McpuPacket $frame
  $expected=if($mode -eq 0){524288}elseif($mode -eq 2){256}else{256*(1+[math]::Floor(2047/[math]::Pow(2,$Shift)))}
  if($result.Cycles -ne 65536 -or $result.Accepted -ne 524288 -or $result.Forwarded -ne $expected -or $result.Shift -ne $Shift -or $result.Bypass -ne [int]($mode -eq 0)){throw "Hardware result mismatch for mode $mode"}
  [pscustomobject]@{Mode=@('Bypass','Filter','ZeroMask')[$mode];Cycles=$result.Cycles;InputValues=$result.Accepted;ForwardedValues=$result.Forwarded;LogicalReduction=$result.Accepted/[double]$result.Forwarded}
  Start-Sleep -Milliseconds 20
 }
}finally{if($serial.IsOpen){$serial.Close()};$serial.Dispose()}
