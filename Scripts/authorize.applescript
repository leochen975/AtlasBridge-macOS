on run argv
  if (count of argv) is not 3 then error "Invalid arguments"
  set helperPath to item 1 of argv
  set helperHash to item 2 of argv
  set verb to item 3 of argv
  if verb is not "apply" and verb is not "restore" then error "Invalid operation"
  set commandText to "set -eu; stage=$(/usr/bin/mktemp -d /private/tmp/atlasbridge-admin.XXXXXXXX); trap '/bin/rm -f \"$stage/tool\"; /bin/rmdir \"$stage\"' EXIT; /bin/cp " & quoted form of helperPath & " \"$stage/tool\"; /bin/chmod 700 \"$stage/tool\"; found=$(/usr/bin/shasum -a 256 \"$stage/tool\" | /usr/bin/awk '{print $1}'); test \"$found\" = " & quoted form of helperHash & "; \"$stage/tool\" " & quoted form of verb
  if verb is "apply" then
    set messageText to "AtlasBridge · 寰图：仅备份并修改本机国家码缓存（不关闭 SIP、不锁定文件）。"
  else
    set messageText to "AtlasBridge · 寰图：恢复此前保存的原始国家码缓存。"
  end if
  return do shell script commandText with administrator privileges with prompt messageText
end run
