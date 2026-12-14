export class ZiaYouTubeDockChild extends JSWindowActorChild {
  async receiveMessage({ name, data }) {
    const doc = this.document;
    if (!doc || doc.location.protocol !== 'https:' ||
        !/(^|\.)youtube\.com$/.test(doc.location.hostname) ||
        !/^\/(?:watch$|shorts\/|live\/|embed\/)/.test(doc.location.pathname)) return null;
    const videos = [...doc.querySelectorAll('.html5-main-video')];
    const video = doc.querySelector('ytd-shorts ytd-reel-video-renderer[is-active] video') ||
      videos.find(el => !el.paused && el.readyState > 1) ||
      videos.find(el => el.closest('#movie_player, #player')) ||
      videos[0] || doc.querySelector('video');
    if (!video || video.readyState < 1) return null;
    switch (name) {
      case 'ZiaDock:SetPlaying':
        if (typeof data?.playing !== 'boolean') return null;
        if (data.playing) {
          if (video.paused || video.ended) {
            try { await video.play(); } catch (_) { return null; }
          }
        } else {
          video.pause();
        }
        break;
      case 'ZiaDock:SetMuted':
        if (typeof data?.muted !== 'boolean') return null;
        video.muted = data.muted;
        if (!video.muted && video.volume === 0) video.volume = 0.5;
        break;
      case 'ZiaDock:Seek': {
        const requested=data?.position;
        if (!Number.isFinite(requested) || !Number.isFinite(video.duration) || video.duration<=0) return null;
        try { video.currentTime=Math.max(0,Math.min(video.duration,requested)); } catch (_) { return null; }
        break;
      }
      case 'ZiaDock:Read':
        break;
      default:
        return null;
    }
    const avatar = doc.querySelector([
      'ytd-watch-metadata #owner #avatar img',
      'ytd-video-owner-renderer #avatar img',
      'ytd-reel-video-renderer[is-active] #avatar img',
      'ytm-slim-owner-renderer img',
      'ytmusic-player-bar #avatar img'
    ].join(','));
    let image = '';
    try {
      const url = new URL(avatar?.currentSrc || avatar?.src || '');
      if (url.protocol === 'https:' && ['yt3.ggpht.com','yt3.googleusercontent.com'].includes(url.hostname))
        image = url.href;
    } catch (_) {}
    return {image, duration:video.duration, position:video.currentTime,
      rate:video.playbackRate, playing:!video.paused && !video.ended,
      flowing:!video.paused && !video.ended && !video.seeking && video.readyState >= 3,
      muted:video.muted || video.volume === 0};
  }
}
