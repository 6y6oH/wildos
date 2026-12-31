import QtQuick
import QtMultimedia

// Made the first time a voice message is played, so opening Messages does
// not wait for the sound system.
Item {
    property alias source: player.source
    readonly property bool playing: player.playbackState === MediaPlayer.PlayingState
    readonly property real progress: player.duration > 0 ? player.position / player.duration : 0

    function toggle(): void {
        if (playing) {
            player.pause();
        } else {
            player.play();
        }
    }
    MediaPlayer {
        id: player
        audioOutput: AudioOutput {}
    }
    Component.onCompleted: player.play()
}
