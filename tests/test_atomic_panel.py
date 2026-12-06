"""Source contracts only: real mixed-DPI frame capture remains required."""
from pathlib import Path
import unittest
ROOT=Path(__file__).resolve().parents[1]
P=(ROOT/'weasel/WeaselUI/WeaselPanel.cpp').read_text(encoding='utf-8-sig')
H=(ROOT/'weasel/WeaselUI/WeaselPanel.h').read_text(encoding='utf-8-sig')
class AtomicPanel(unittest.TestCase):
 def test_no_intermediate_geometry(self):
    self.assertNotIn('_ResizeWindow',P+H)
    reposition=P.split('void WeaselPanel::_RepositionWindow(',1)[1].split('void WeaselPanel::_TextOut',1)[0]
    self.assertNotIn('SetWindowPos(',reposition)
    self.assertIn('m_framePosition=POINT{x,y}',reposition)
    prepare=P.split('bool WeaselPanel::PrepareHiddenMonitor()',1)[1].split('void WeaselPanel::_InitFontRes',1)[0]
    self.assertLess(prepare.index('ShowWindow(SW_HIDE)'),prepare.index('::SetWindowPos('))
    self.assertIn('if (!PrepareHiddenMonitor())',P)
    self.assertIn('m_layout->GetContentSize()',reposition)
 def test_target_bitmap_and_single_publish(self):
    paint=P.split('void WeaselPanel::DoPaint(',1)[1].split('void WeaselPanel::RedrawWindow()',1)[0]
    self.assertIn('m_layout->GetContentSize()',paint)
    self.assertNotIn('GetClientRect(&rcw)',paint)
    self.assertIn('if (renderOk && drawn && !hide_candidates)',paint)
    self.assertIn('m_frameDirty=!_LayerUpdate(rcw, memDC)',paint)
    self.assertIn('CreateDIBSection',paint)
    self.assertIn('ZeroMemory(pixels',paint)
    self.assertIn('m_hasDrawableFrame=false;',paint)
    self.assertIn('POINT WindowPosAtScreen = m_framePosition',P)
    self.assertEqual(P.count('const BOOL ok=UpdateLayeredWindow('),1)
 def test_reentry_and_retry(self):
    self.assertIn('if (m_refreshing || m_painting) return;',P)
    self.assertIn('if (!m_refreshing && !m_painting) {',P)
    self.assertIn('if (m_frameDirty) Refresh();',P)
    self.assertIn('if (!m_frameDirty) {',P)
    self.assertIn('m_hasFramePosition=false;',P)
    self.assertIn('!m_hasFramePosition || !pDWR',P)
    self.assertIn('if (!m_refreshing) Refresh();',P)
    self.assertIn('if (renderOk && !drawn)',P)
 def test_first_frame_gate(self):
    ui=(ROOT/'weasel/WeaselUI/WeaselUI.cpp').read_text(encoding='utf-8-sig')
    self.assertIn('m_status.composing && !m_hasAnchor',P)
    self.assertIn('!hadCaret || monitor!=m_hMonitor || !m_dpiReady',P)
    self.assertEqual(ui.count('if (!panel.CanShowFrame())'),2)
    self.assertIn('m_dpiMonitor=nullptr;',P)
    self.assertIn('CreeMonitorDpi(hMonitor',P)
    self.assertIn('CreeDpiScope dpiScope;',ui)
    self.assertIn('showRequested=true;',ui)
    self.assertNotIn('UIImpl::timer =',ui)
    self.assertIn('GetPropW(hwnd,L"CreeIME.UI.AutoHide")',ui)
    self.assertIn('GetTickCount64()<self->deadline',ui)
    self.assertIn('showRequested=false;',ui)
    self.assertIn('pimpl_->showRequested && pimpl_->panel.CanShowFrame()',ui)
    self.assertIn('!m_dpiReady || !pDWR || !pDWR->pRenderTarget',P)
    self.assertIn('void WeaselPanel::ResetAnchor()',P)
    self.assertIn('m_dpiPending=true;',P)
    comp=(ROOT/'weasel/WeaselTSF/Composition.cpp').read_text(encoding='utf-8-sig')
    self.assertLess(comp.index('_cand->StageInputPosition(extent.position,currentView)'),comp.index('_UpdateUI(*response, _status)'))
    self.assertIn('if (!positioned && (clipped || !_cand->HoldInputPosition(currentView))) _cand->InvalidateInputPosition();',comp)
    self.assertIn('_positionReads.cancel()',comp)
    self.assertIn('_CompletePositionRead(_ticket)',comp)
    self.assertNotIn('_RepositionWindow(true)',P)
    self.assertNotIn('if (adj)',P)
    self.assertIn('if (_cand->StageInputPosition(extent.position,currentView))',comp)
    self.assertIn('CreeNearCaret',P)
    cand=(ROOT/'weasel/WeaselTSF/CandidateList.cpp').read_text(encoding='utf-8-sig')
    self.assertIn('_caretLease.may_hold',cand)
    self.assertIn('_caretLease.reset()',cand)
    dw=(ROOT/'weasel/WeaselUI/DirectWriteResources.cpp').read_text(encoding='utf-8-sig')
    self.assertIn('pRenderTarget->SetDpi(96.0f,96.0f)',dw)
if __name__=='__main__': unittest.main(verbosity=2)

