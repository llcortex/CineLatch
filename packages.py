"""Storage operations for Finder packages and legacy CineLatch libraries."""
from media import ROOT,LIB,read,write,probe
from pathlib import Path
import os, tempfile, shutil, hashlib, re

EXTENSIONS={'.cinelatch','.cutroom'}

def directory(key):
    if re.fullmatch(r'\d{8}-\d{6}-[a-f0-9]{5}',key):
        return LIB/key
    p=Path(key)
    if p.is_absolute() and p.suffix.lower() in EXTENSIONS:
        return p
    raise ValueError('Select a .cinelatch project.')

def destination(path):
    p=Path(path).expanduser().absolute()
    if p.suffix.lower()!='.cinelatch' or any(d.suffix.lower() in EXTENSIONS for d in p.parents):
        raise ValueError('Choose a .cinelatch name outside other projects.')
    if os.path.lexists(p):raise FileExistsError('Choose a new name. This project already exists.')
    p.parent.mkdir(exist_ok=True,parents=True)
    return p

def fingerprint(path):
    with open(path,'rb') as f:
        size=os.fstat(f.fileno()).st_size
        h=hashlib.sha256(str(size).encode())
        for offset in (0,size//2,max(0,size-65536)):
            f.seek(offset);h.update(f.read(65536))
        return h.hexdigest()

def finish(source,target):
    write(source/'project.json',{'format':'CineLatch','schema':1})
    if os.path.lexists(target):raise FileExistsError('Project name is already taken.')
    source.rename(target)
    write(ROOT/'current.json',str(target))

def duplicate(src,target):
    out=destination(target)
    with tempfile.TemporaryDirectory(dir=out.parent) as work:
        temp=Path(work)/'Project'
        temp.mkdir()
        for f in src.iterdir():
            if f.is_symlink() or not f.is_file():continue
            if f.name in {'edit.json','analysis.json','voice.wav','source.mp4','strip.jpg','speech.json','latest.json'} or f.suffix.lower() in {'.srt','.mp4','.vtt'}:
                shutil.copy2(f,temp/f.name)
        for name in ('edit.json','analysis.json','source.mp4','strip.jpg'):
            if not (temp/name).is_file():raise ValueError('Missing '+name)
        finish(temp,out)

def relink(src,a,video):
    f=Path(video).resolve(strict=True)
    if not f.is_file() or src.resolve() in f.parents:raise ValueError('Choose the original video outside this project.')
    meta=probe(f)
    v=next((s for s in meta['streams'] if s['codec_type']=='video' and not s.get('disposition',{}).get('attached_pic')),None)
    if not v or abs(float(v.get('duration') or meta['format']['duration'])-a['duration'])>.25:
        raise ValueError('The duration differs. Choose the same original video.')
    sig=fingerprint(f)
    if a.get('fingerprint',sig)!=sig:raise ValueError('The selected file does not match the original video.')
    write(src/'analysis.json',dict(a,path=str(f),fingerprint=sig))
