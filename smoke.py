from editor import *
import media
with tempfile.TemporaryDirectory() as work:
    media.LIB=Path(work)
    p=ingest(project()[0]/'source.mp4','hi',20,False)
    a=read(p/'analysis.json');e=read(p/'edit.json')
    print(len(a['words']),len(e['clips']),e['clips'][0])
    assert len(a['words'])>10 and len(a['samples'])>180
    render(p,a,e)
    print(probe(p/read(p/'latest.json')['file'])['format']['duration'])
