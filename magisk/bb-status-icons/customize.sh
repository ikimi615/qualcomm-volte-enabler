SKIPUNZIP=0

set_perm "$MODPATH/service.sh" 0 0 0755
set_perm_recursive "$MODPATH/system/bin" 0 2000 0755 0755
