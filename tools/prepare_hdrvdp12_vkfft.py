"""Apply the pinned VkFFT Bluestein fix once, or verify an existing application.

Run from any directory: python tools/prepare_hdrvdp12_vkfft.py
No network, no commit, no change to the IQM gitlink.
"""
import hashlib, json, os, pathlib, subprocess, sys
P=pathlib.Path
ROOT=P(__file__).resolve().parents[1]
PATCH=ROOT/'patches/vkfft/vkfft-bluestein-descriptors.patch'
META=ROOT/'patches/vkfft/vkfft-patch-manifest.json'
SUB=ROOT/'lib/VkFFT'
ENV=dict(os.environ,GIT_OPTIONAL_LOCKS='0')

def require(c,m):
    if not c:raise RuntimeError(m)
def git(*a,check=True):
    p=subprocess.run(['git','-C',str(SUB),*map(str,a)],env=ENV,stdout=subprocess.PIPE,stderr=subprocess.PIPE,timeout=120)
    if check:require(p.returncode==0,'Git failed: '+' '.join(map(str,a))+'; '+p.stderr.decode(errors='replace'))
    return p
def norm_sha(path):
    return hashlib.sha256(path.read_bytes().replace(b'\r\n',b'\n')).hexdigest()
def main():
    m=json.loads(META.read_text(encoding='utf-8'))
    # Git may normalize the patch text on checkout; hash its canonical LF bytes.
    require(norm_sha(PATCH)==m['patch_sha256'],'Patch integrity changed')
    require(git('rev-parse','HEAD').stdout.decode().strip()==m['base_commit'],'Unexpected VkFFT HEAD; initialize pinned submodule first')
    expected=m['patched_lf_sha256']
    changed=set(git('diff','--name-only','-z','HEAD','--').stdout.decode().split('\0'))-{''}
    require(changed<=set(expected),'Unrelated tracked VkFFT changes; refusing to modify')
    require(not git('diff','--cached','--name-only').stdout.strip(),'VkFFT has staged changes; refusing to modify')
    if all(norm_sha(SUB/f)==h for f,h in expected.items()):
        print('VKFFT_PATCH_ALREADY_APPLIED=True');return
    require(not changed,'Partially applied or modified VkFFT source; refusing to overwrite')
    # Check with Git before writing. Ignore line-ending whitespace differences
    # only; exact normalized post-application hashes are still mandatory.
    git('apply','--check','--ignore-space-change',PATCH)
    git('apply','--ignore-space-change','--whitespace=nowarn',PATCH)
    require(all(norm_sha(SUB/f)==h for f,h in expected.items()),'Applied source hash mismatch; inspect local submodule before building')
    require(set(git('diff','--name-only','-z','HEAD','--').stdout.decode().split('\0'))-{''}==set(expected),'Unexpected changed VkFFT files')
    print('VKFFT_PATCH_APPLIED=True')
if __name__=='__main__':
    try:main()
    except Exception as e:print('VKFFT_PATCH_ERROR: '+str(e),file=sys.stderr);sys.exit(1)
