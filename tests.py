from editor import *
from transcribe import convert,from_log
import unittest
class Test(unittest.TestCase):
    def setUp(self):
        self.a=dict(duration=400,words=[],wave=[.1]*900,samples=[dict(face=None,motion=3)]*1600)
    def test_transcript_recovery(self):
        with tempfile.TemporaryDirectory() as d:
            path=Path(d)/'speech.log'
            path.write_bytes('[00:00:01.000 --> 00:00:03.000]  क्या हुआ '.encode()+bytes([0xe0,0xa4])+b'\n')
            out=from_log(path)
            self.assertEqual([w['text'] for w in out],['क्या','हुआ'])
            self.assertAlmostEqual(out[-1]['e'],3.0)
    def test_visual(self):
        e=draft(self.a,180);validate(self.a,e)
        self.assertEqual(sum(map(frames,e['clips'])),5400)
        self.assertLessEqual(e['clips'][0]['end']-e['clips'][0]['start'],3)
        e['clips'].append(dict(start=0,end=.4))
        self.assertRaises(ValueError,validate,self.a,e)
    def test_hook(self):
        a=self.a
        a['words']=convert([dict(offsets={'from':500,'to':2400},text='hello friends'),dict(offsets={'from':22000,'to':24100},text='What a surprise!')])
        e=draft(a,60);validate(a,e)
        self.assertGreater(e['clips'][0]['start'],21)
        self.assertLess(e['clips'][1]['end'],3)
        self.assertIn('surprise!',subtitles(a,e,e['clips'][0]))
    def test_bounds(self):
        e=draft(self.a,30)
        for k,v in [('start',-1),('end',401),('focus',1.8)]:
            self.assertRaises(ValueError,validate,self.a,{**e,'clips':[dict(e['clips'][0],**{k:v})]})
if __name__=='__main__':unittest.main()
