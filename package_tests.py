from editor import *
import unittest
from unittest.mock import patch

class PackageTests(unittest.TestCase):
    def test_package_lifecycle(self):
        with tempfile.TemporaryDirectory() as work, patch.object(packages,'ROOT',Path(work)):
            path=Path(work).resolve()
            original=path/'my original.mp4'
            ff('-f','lavfi','-i','testsrc2=size=640x360:duration=2:rate=30','-c:v','libx264',original)
            parent=path/'Working folder'
            doc=packages.destination(parent/'Cut 1.cinelatch')
            with tempfile.TemporaryDirectory(dir=parent) as stage:
                folder=ingest(original,'auto',60,False,Path(stage))
                packages.finish(folder,doc)
            self.assertEqual(read(path/'current.json'),str(doc))
            _,a,e=project(str(doc));validate(a,e)
            copy=parent/'Other.cinelatch'
            doc=doc.rename(parent/'Legacy.cutroom')
            write(doc/'project.json',{'format':'Cutroom','schema':1})
            self.assertEqual(project(str(doc))[0],doc)
            packages.duplicate(doc,copy)
            self.assertEqual(read(copy/'project.json')['format'],'CineLatch')
            self.assertEqual(read(doc/'project.json')['format'],'Cutroom')
            self.assertRaises(FileExistsError,packages.duplicate,doc,copy)
            e['clips'][0]['caption']='Test'
            write(copy/'edit.json',e)
            self.assertNotEqual(read(doc/'edit.json'),read(copy/'edit.json'))
            moved=original.rename(path/'relocated.mp4')
            self.assertRaises(ValueError,packages.relink,copy,a,doc/'source.mp4')
            packages.relink(copy,a,moved)
            p,linked,edit=project(str(copy))
            self.assertEqual(linked['path'],str(moved))
            render(p,linked,edit)
            self.assertTrue((p/read(p/'latest.json')['file']).exists())
            self.assertEqual(read(doc/'analysis.json')['path'],str(original))
    def test_roots(self):
        self.assertRaises(ValueError,packages.directory,'../../bad')
        self.assertRaises(ValueError,packages.destination,'nested.cinelatch/inner.cinelatch')
        self.assertEqual(packages.directory('20260101-123456-a1b2c').parent,LIB)
if __name__=='__main__':unittest.main()
