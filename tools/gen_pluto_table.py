import sys, os
sys.path.insert(0, os.path.expanduser('~/.local/lib/python3.10/site-packages'))
sys.path.insert(0, os.path.expanduser('~/.local/lib/python3.12/site-packages'))
import swisseph as swe
swe.set_ephe_path('tools/swep')
JD0, STEP, COUNT = 2415020.5, 5, 14683
vals = [swe.calc_ut(JD0 + k * STEP, swe.PLUTO, swe.FLG_SWIEPH | swe.FLG_SPEED)[0][0] for k in range(COUNT)]
path = 'astro_core/lib/src/pluto_table.dart'
src = open(path, encoding='utf-8').read()
tail = src[src.index('/// Continuous (unwrapped)'):]
lines = []
for k in range(0, COUNT, 12):
    lines.append('  ' + ', '.join(f'{v:.4f}' for v in vals[k:k + 12]) + ',')
head = ('// GENERATED FILE — do not edit by hand.\n'
        '// Source: Swiss Ephemeris semo_18.se1, geocentric tropical Pluto,\n'
        '// 5-day steps 1900-01-01 .. 2100-12-27, regenerated 2026-12-22.\n'
        f'const double plutoJdStart = {JD0};\n'
        f'const int plutoStepDays = {STEP};\n'
        f'const int plutoCount = {COUNT};\n\n'
        'const List<double> plutoLongitudes = <double>[\n' + '\n'.join(lines) + '\n];\n\n')
open(path, 'w', encoding='utf-8').write(head + tail)
print('written', COUNT, 'values')
