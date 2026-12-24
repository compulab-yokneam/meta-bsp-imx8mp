# Grouped CompuLab images may list a board DTB both directly and via a group.
# FIT node names use basenames, so include each DTB/overlay exactly once.
python __anonymous() {
    if d.getVar('COMPULAB_FITIMAGE') != '1' or 'compulab-mx8mp' not in (d.getVar('MACHINEOVERRIDES') or '').split(':'):
        return

    trees = list(dict.fromkeys((d.getVar('KERNEL_DEVICETREE') or '').split()))
    names = [tree.rsplit('/', 1)[-1] for tree in trees]
    if len(names) != len(set(names)):
        bb.fatal('CompuLab FIT device-tree basenames must be unique')
    default = d.getVar('FIT_CONF_DEFAULT_DTB') or ''
    if not default.endswith('.dtb') or default not in names:
        bb.fatal('FIT_CONF_DEFAULT_DTB must name an included base DTB')
    d.setVar('KERNEL_DEVICETREE', ' '.join(trees))
}
