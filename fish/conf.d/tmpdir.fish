# 一時ファイルの置き場を NVMe にする。/mnt/nvme/tmp が無いマシンでは何もしない。
# TMPDIR が指定済み（親から引き継いだ値、先に読まれる secrets.fish が ~/.env から
# 入れた値）なら上書きしない。
if test -d /mnt/nvme/tmp; and not set -q TMPDIR
    set -gx TMPDIR /mnt/nvme/tmp
end
