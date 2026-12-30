# Changed for Vinylo

This is speech_to_text 7.5.0 from pub.dev, without its example and tests. One change, in
`stopCurrentListen` of `darwin/.../SpeechToTextPlugin.swift`:

The plugin always lets the audio session go when it stops listening, with the "call ended" signal. When
Vinylo keeps another app's music paused (OtherAudioBridge.swift), that started the music again. It now
gives that session back and keeps it active, unless the music plays again already.

To update: copy the new version here and make the change again.
