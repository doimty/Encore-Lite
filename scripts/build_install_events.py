"""Build a read-only iOS 16 app install and update observer."""
from build_uikit import ROOT, compile_ios, sign

out = ROOT / 'build/diagnostics/install-events'
out.parent.mkdir(exist_ok=True, parents=True)
compile_ios(ROOT / 'diagnostics/install-events.m', out, '16.0', ['-fobjc-arc', '-Wl,-dead_strip_dylibs'])
sign(out)
