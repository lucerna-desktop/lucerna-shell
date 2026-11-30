#!/usr/bin/env bash
# Imprime os nós /dev/dri do vkms (o driver de tela virtual do kernel, que o
# job hypr carrega no runner para o Hyprland ter um dispositivo DRM): o card e,
# se houver, o render node, um por linha, card antes de render, em ordem
# numérica. Achados pelo driver (ou o dispositivo faux vkms) no sysfs, nunca pelo número: no runner do
# GitHub o número muda, e o hyperv_drm da VM fica ao lado. Só entra o nó que
# existe em <dev>/dri; os conectores (card1-Virtual-1) ficam de fora. Os
# caminhos saem sempre como /dev/dri/<nó> (o caminho de verdade, para o
# `docker run --device` e o AQ_DRM_DEVICES). Sem nenhum, sai com 1.
#   ci/vkms-card.sh [SYSFS] [DEVFS]   (padrão /sys e /dev; os testes passam falsos)
set -euo pipefail

sysfs=${1:-/sys}
devfs=${2:-/dev}

found=()
for kind in card renderD; do
    while IFS= read -r name; do
        # O driver vkms ou, nos kernels novos, o dispositivo faux chamado vkms
        # (/sys/devices/faux/vkms, com o driver faux_driver).
        driver=$(readlink -f "$sysfs/class/drm/$name/device/driver" 2> /dev/null || true)
        device=$(readlink -f "$sysfs/class/drm/$name/device" 2> /dev/null || true)
        [ "${driver##*/}" = vkms ] || [ "${device##*/}" = vkms ] || continue
        [ -e "$devfs/dri/$name" ] || continue
        found+=("/dev/dri/$name")
    done < <(find "$sysfs/class/drm" -mindepth 1 -maxdepth 1 -name "${kind}[0-9]*" ! -name '*-*' -printf '%f\n' 2> /dev/null | sort -V)
done

if [ ${#found[@]} = 0 ]; then
    echo "ci/vkms-card.sh: nenhum card do vkms em $sysfs/class/drm (o modprobe vkms rodou?)" >&2
    exit 1
fi
printf '%s\n' "${found[@]}"
