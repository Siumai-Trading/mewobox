copy_script_tree() {
    local source=$1 destination=$2 revision=
    mkdir -p -- "$destination" || return 1
    cp -R -- "$source/install.sh" "$source/sing-box.sh" "$source/src" \
        "$source/LICENSE" "$source/README.md" "$destination/" || return 1
    chmod +x -- "$destination/sing-box.sh" || return 1

    if [[ -e $source/.git ]]; then
        revision=$(git -C "$source" rev-parse HEAD) || return 1
    fi
    printf '%s\n' "$revision" >"$destination/.mewobox-revision"
}

clone_private_script() {
    local destination=$1 version=$2 ref=main
    if [[ -n $version ]]; then
        if [[ ${version#v} =~ ^[0-9]+(\.[0-9]+)+$ ]]; then
            ref=mewobox-v${version#v}
        else
            err "脚本版本格式应为 vX.Y.Z。"
            return 1
        fi
    fi
    if ! GIT_TERMINAL_PROMPT=0 \
        GIT_SSH_COMMAND="${GIT_SSH_COMMAND:-ssh -o BatchMode=yes -o StrictHostKeyChecking=yes}" \
        git clone --quiet --depth 1 --single-branch --branch "$ref" \
            git@github.com:Siumai-Trading/mewobox.git "$destination"; then
        err "无法读取私有 Mewobox 仓库的 $ref。请检查 Git、GitHub SSH 读取权限和主机密钥。"
        return 1
    fi
    if [[ ! -s $destination/install.sh || ! -s $destination/sing-box.sh ||
          ! -s $destination/src/private-source.sh ]]; then
        err "私有仓库中的 $ref 缺少 Mewobox 安装文件。"
        return 1
    fi
}

update_private_script() (
    local stage previous= revision
    stage=$(mktemp -d "${is_sh_dir}.update.XXXXXXXX") || {
        err "无法创建脚本更新目录。"
        return 1
    }
    trap 'if [[ -d "$stage/previous" && ! -e "$is_sh_dir" ]]; then
              if ! mv -- "$stage/previous" "$is_sh_dir"; then
                  printf "请从 %s 恢复原脚本目录。\n" "$stage/previous" >&2
                  exit 1
              fi
          fi
          rm -rf -- "$stage"' EXIT
    trap 'exit 1' HUP INT TERM

    clone_private_script "$stage/source" "$1" || return 1
    if ! copy_script_tree "$stage/source" "$stage/replacement"; then
        err "无法准备 Mewobox 更新文件。"
        return 1
    fi
    IFS= read -r revision <"$stage/replacement/.mewobox-revision"
    [[ ! -f $is_sh_dir/.mewobox-revision ]] ||
        IFS= read -r previous <"$is_sh_dir/.mewobox-revision"
    if [[ -n $revision && $revision == "$previous" ]]; then
        msg "当前已使用所选 Mewobox 版本。"
        return 0
    fi

    if ! mv -- "$is_sh_dir" "$stage/previous" ||
       ! mv -T -- "$stage/replacement" "$is_sh_dir"; then
        err "无法替换 Mewobox 脚本目录。"
        return 1
    fi
    msg "Mewobox 脚本已更新至 ${revision:0:12}。"
)

reinstall_private_script() (
    local stage
    stage=$(mktemp -d) || {
        err "无法创建脚本重装目录。"
        return 1
    }
    trap 'rm -rf -- "$stage"' EXIT
    trap 'exit 1' HUP INT TERM

    clone_private_script "$stage/source" "" || return 1
    is_reinstall=1
    uninstall || return 1
    bash "$stage/source/install.sh"
)
