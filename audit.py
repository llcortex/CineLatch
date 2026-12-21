"""Read-only diagnostics for an imported project. No edits or exports."""
from editor import *
def inspect_project(p):
    a=read(p/'analysis.json');e=read(p/'edit.json')
    clips=e['clips']
    print(a['name'],round(a['duration'],2),'seconds,',len(a['samples']),'visual samples,',len(a['words']),'words')
    print(len(clips),'clips,',sum(map(frames,clips))/30,'seconds')
    validate(a,e)
    print('Coverage:')
    for k,c in enumerate(clips):
        s,t=c['start'],c['end']
        fs=a['samples'][int(4*s):int(4*t)+1]
        caption=' '.join(g[2] for g in cues(a,c))
        print(f'{k+1:02}  {s:7.2f}–{t:7.2f}  faces {sum(bool(f["face"]) for f in fs)}/{len(fs)}  {caption[:80]}')
if __name__=='__main__':inspect_project(LIB/sys.argv[1] if len(sys.argv)>1 else project()[0])
