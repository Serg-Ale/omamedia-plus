import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire
import qs.Ui
import qs.Commons
import QtQuick.Effects

BarWidget {
  id: root
  moduleName: "famas.media-plus"

  readonly property var mediaService: bar?.shell?.firstPartyServiceFor("famas.media-plus")
  readonly property var activePlayer: mediaService ? mediaService.activePlayer : null
  readonly property var sourcePlayers: mediaService ? mediaService.sourcePlayers : []

  readonly property bool hasMedia: activePlayer !== null && (activePlayer.trackTitle || activePlayer.trackArtist)
  readonly property string playIcon: activePlayer && activePlayer.isPlaying ? "󰏤" : "󰐊"
  readonly property string title: trackTitleFor(activePlayer)
  readonly property string artist: trackArtistFor(activePlayer)

  property bool popupOpen: false
  property string openSinkMenu: ""

  // ------------------------------------------------------- audio source
  //
  // The app that currently produces audio (player, browser, ...): used by the
  // source badge in the popup's top-right corner. Clicking the badge focuses
  // that app's window.

  readonly property var mprisPlayers: Mpris.players ? Mpris.players.values : []
  readonly property var nodes: Pipewire.nodes ? Pipewire.nodes.values : []

  readonly property var playbackStreams: {
    var list = []
    for (var i = 0; i < nodes.length; i++) {
      var n = nodes[i]
      if (n && n.isStream && isPlaybackStream(n) && n.audio) list.push(n)
    }
    return list
  }

  // Source descriptor: { kind, app, label, icon, playing } or null.
  // Follows the media service's active player selection (the same player the
  // source list highlights and the card shows), so the badge never disagrees
  // with the selected source — paused players included. PipeWire streams are
  // only a fallback when no MPRIS player exists at all.
  readonly property var source: {
    var player = mediaService && mediaService.activePlayer && playerHasMetadata(mediaService.activePlayer)
      ? mediaService.activePlayer : null
    var fallback = null
    if (!player) {
      for (var i = 0; i < mprisPlayers.length; i++) {
        var p = mprisPlayers[i]
        if (!p || !p.isPlaying || !playerHasMetadata(p) || isProxyPlayer(p)) continue
        fallback = p
        break
      }
    }

    if (player || fallback) {
      var chosen = player || fallback
      var browserInfo = mediaService ? mediaService.browserSourceInfo(chosen) : null
      var app = browserInfo && browserInfo.app ? browserInfo.app : playerAppName(chosen)
      var label = playerLabel(chosen)
      var browserLabel = browserInfo && browserInfo.label ? browserInfo.label : ""
      return {
        kind: "player",
        app: app,
        label: browserLabel || label || app || "Player",
        icon: browserLabel === "YouTube Music"
          ? ""
          : resolveIcon(iconCandidates(app, browserLabel || label)),
        iconGlyph: sourceGlyph(browserLabel || label),
        playing: player ? !!player.isPlaying : true
      }
    }

    if (playbackStreams.length > 0) {
      var stream = playbackStreams[0]
      var sLabel = streamLabel(stream)
      var sApp = String(nodeProps(stream)["application.name"] || sLabel)
      return {
        kind: "stream",
        app: sApp,
        label: sLabel || "Audio",
        icon: resolveIcon(iconCandidates(sApp, sLabel)),
        playing: true
      }
    }

    return null
  }

  readonly property bool hasSource: source !== null
  readonly property bool sourcePlaying: source ? source.playing : false

  function isProxyPlayer(player) {
    var dbusName = String(player && player.dbusName || "").toLowerCase()
    var desktopEntry = String(player && player.desktopEntry || "").toLowerCase()
    return dbusName.indexOf("playerctld") !== -1 || desktopEntry === "playerctld"
  }

  function playerHasMetadata(player) {
    return !!(player && (player.trackTitle || player.trackArtist || player.identity || player.desktopEntry))
  }

  function playerAppName(player) {
    return player ? (player.desktopEntry || player.identity || "") : ""
  }

  function playerLabel(player) {
    if (!player) return ""
    var label = String(player.identity || player.desktopEntry || "").replace(/^Mozilla\s+/i, "")
    if (label === "zen") return "Zen"
    return label
  }

  function cleanTrackText(value) {
    var text = String(value || "").trim()
    text = text.replace(/^file:\/\//, "")
    text = text.split("/").pop()
    return text.replace(/\.(mp3|flac|ogg|opus|wav|m4a|aac|webm)$/i, "")
  }

  function trackTitleFor(player) {
    var title = cleanTrackText(player ? player.trackTitle : "")
    if (!title) return ""
    if (player && player.trackArtist) return title
    var separator = title.indexOf(" - ")
    return separator > 0 ? title.substring(separator + 3).trim() : title
  }

  function trackArtistFor(player) {
    var artist = cleanTrackText(player ? player.trackArtist : "")
    if (artist) return artist
    var title = cleanTrackText(player ? player.trackTitle : "")
    var separator = title.indexOf(" - ")
    return separator > 0 ? title.substring(0, separator).trim() : ""
  }

  function isPlaybackStream(node) {
    if (!node || !node.isStream) return false
    if (node.isSink === true) return true
    var mediaClass = String(node.type || "")
    return mediaClass.indexOf("Stream/Output/Audio") !== -1
      || mediaClass.indexOf("AudioOutStream") !== -1
      || mediaClass.indexOf("Output") !== -1
  }

  function nodeProps(node) {
    return node && node.ready && node.properties ? node.properties : {}
  }

  function streamLabel(node) {
    if (!node) return ""
    var p = nodeProps(node)
    return p["application.name"]
      || node.description
      || p["media.name"]
      || p["node.name"]
      || node.name
      || ""
  }

  function iconAliases(name) {
    var aliases = {
      "spotify": ["spotify-client"],
      "chrome": ["google-chrome"],
      "google-chrome": ["chrome"],
      "chromium": ["chromium-browser"],
      "firefox": ["firefox-esr"],
      "zen": ["zen-browser"],
      "youtube music": ["youtube-music", "youtube"],
      "youtube-music": ["youtube-music", "youtube"],
      "youtube": ["youtube"]
    }
    return aliases[String(name || "").trim().toLowerCase()] || []
  }

  function iconCandidates(appName, label) {
    var names = []
    var seen = {}
    function push(value) {
      var v = String(value || "").trim().toLowerCase()
      if (!v || seen[v]) return
      seen[v] = true
      names.push(v)
    }
    push(label)
    var extra = iconAliases(label)
    for (var i = 0; i < extra.length; i++) push(extra[i])
    push(appName)
    extra = iconAliases(appName)
    for (var j = 0; j < extra.length; j++) push(extra[j])
    return names
  }

  function resolveIcon(names) {
    for (var i = 0; i < names.length; i++) {
      var path = Quickshell.iconPath(names[i], true)
      if (!path || path.length === 0) continue
      if (path.indexOf("file://") === 0 || path.indexOf("image://") === 0) return path
      if (path.charAt(0) === "/") return Util.fileUrl(path)
      return path
    }
    return ""
  }

  function sourceGlyph(label) {
    var value = String(label || "").toLowerCase()
    if (value.indexOf("youtube music") !== -1) return "󰎆"
    if (value.indexOf("youtube") !== -1) return "󰗃"
    return ""
  }

  function focusSource() {
    var s = source
    if (!s || !s.app) return
    Quickshell.execDetached([
      Quickshell.env("OMARCHY_PATH") + "/bin/omarchy-hyprland-focus-app",
      s.app
    ])
  }

  function close() { popupOpen = false }

  function formatTime(seconds) {
    var totalSeconds = Math.max(0, Math.floor(Number(seconds) || 0))
    var minutes = Math.floor(totalSeconds / 60)
    var remainingSeconds = totalSeconds % 60
    return minutes + ":" + (remainingSeconds < 10 ? "0" : "") + remainingSeconds
  }

  property real maxLabelWidth: 180

  // ------------------------------------------------------ island colour
  // Dominant colour of the album art, tinted into a pill behind the widget.
  property color artColor: "transparent"
  readonly property bool hasArtColor: artColor.a > 0

  // Browsers (Chromium family) publish their own logo as the "cover". When that
  // happens, use the site's favicon instead: a gradient of its palette behind a
  // crisp icon, rather than a blur of the browser logo.
  property color artColor2: "transparent"
  property string faviconPath: ""
  readonly property string rawArtUrl: activePlayer && activePlayer.trackArtUrl ? String(activePlayer.trackArtUrl) : ""
  // Chrome also writes real artwork (YouTube thumbnails...) to the same kind of
  // temp file, so tell the two apart by shape: its logo is a 256x256 square.
  readonly property bool browserTempArt: rawArtUrl !== ""
    && /^file:\/\/\/tmp\/\.[^\/]+$/.test(rawArtUrl)
    && /chrom|brave|edge|vivaldi/i.test(String(activePlayer.dbusName || "") + " " + String(activePlayer.identity || ""))
  // Firefox-family browsers (Zen) publish no artwork at all: use the favicon too.
  readonly property bool geckoNoArt: rawArtUrl === "" && activePlayer
    && /firefox|zen/i.test(String(activePlayer.dbusName || "") + " " + String(activePlayer.desktopEntry || "") + " " + String(activePlayer.identity || ""))
  readonly property bool browserLogoArt: geckoNoArt || (browserTempArt
    && logoProbe.status === Image.Ready && logoProbe.implicitWidth === 256 && logoProbe.implicitHeight === 256)
  Image {
    id: logoProbe
    visible: false
    asynchronous: true
    source: root.browserTempArt ? root.rawArtUrl : ""
  }
  readonly property string faviconUrl: browserLogoArt && faviconPath !== "" ? "file://" + faviconPath : ""
  readonly property bool faviconMode: faviconUrl !== ""
  // Cover to blur: none when it is just the browser logo.
  readonly property string coverUrl: browserLogoArt ? "" : rawArtUrl
  readonly property string lookupTitle: browserLogoArt && activePlayer ? String(activePlayer.trackTitle || "") : ""
  onLookupTitleChanged: {
    faviconPath = ""
    artColor = "transparent"
    artColor2 = "transparent"
    if (lookupTitle !== "") faviconTimer.restart()
  }
  Component.onCompleted: if (lookupTitle !== "") faviconTimer.restart()
  Timer {
    id: faviconTimer
    interval: 300
    onTriggered: {
      faviconProc.running = false
      faviconProc.command = ["python3", "-I", Qt.resolvedUrl("favicon.py").toString().replace("file://", ""), root.lookupTitle]
      faviconProc.running = true
    }
  }
  Process {
    id: faviconProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: root.faviconPath = String(text || "").trim()
    }
  }
  readonly property color islandFg: (hasArtColor || island.hasCover) ? "white" : bar.barForeground

  Canvas {
    id: probe
    width: 32
    height: 32
    visible: false
    property string url: root.browserLogoArt ? root.faviconUrl : root.rawArtUrl
    onUrlChanged: {
      if (url) { loadImage(url); if (isImageLoaded(url)) requestPaint() }
      else { root.artColor = "transparent"; root.artColor2 = "transparent" }
    }
    Component.onCompleted: if (url) loadImage(url)
    onImageLoaded: requestPaint()
    onPaint: {
      if (!url || !isImageLoaded(url)) return
      var ctx = getContext("2d")
      ctx.clearRect(0, 0, 32, 32)
      ctx.drawImage(url, 0, 0, 32, 32)
      var d = ctx.getImageData(0, 0, 32, 32).data
      if (root.faviconMode) { root.paletteFromFavicon(d); return }
      var r = 0, g = 0, b = 0, wsum = 0
      for (var i = 0; i < d.length; i += 4) {
        var chroma = (Math.max(d[i], d[i + 1], d[i + 2]) - Math.min(d[i], d[i + 1], d[i + 2])) / 255
        var w = (chroma + 0.05) * (chroma + 0.05)
        r += d[i] * w; g += d[i + 1] * w; b += d[i + 2] * w; wsum += w
      }
      if (wsum <= 0) return
      var c = Qt.rgba(r / wsum / 255, g / wsum / 255, b / wsum / 255, 1)
      var h = c.hslHue < 0 ? 0 : c.hslHue
      var sat = c.hslHue < 0 ? 0 : Math.min(0.85, Math.max(c.hslSaturation, 0.35))
      root.artColor = Qt.hsla(h, sat, Math.min(0.38, Math.max(0.22, c.hslLightness)), 1)
    }
  }

  // Two most characteristic colours of a small icon (saturation x frequency),
  // darkened so white text stays readable.
  function paletteFromFavicon(d) {
    var buckets = {}
    for (var i = 0; i < d.length; i += 4) {
      if (d[i + 3] < 128) continue
      var k = (d[i] >> 5) * 64 + (d[i + 1] >> 5) * 8 + (d[i + 2] >> 5)
      buckets[k] = (buckets[k] || 0) + 1
    }
    var list = []
    for (var key in buckets) {
      var kk = parseInt(key)
      var c = Qt.rgba(((kk >> 6) * 32 + 16) / 255, (((kk >> 3) & 7) * 32 + 16) / 255, ((kk & 7) * 32 + 16) / 255, 1)
      var sat = c.hslSaturation
      var light = c.hslLightness
      list.push({ c: c, score: buckets[key] * Math.pow(sat, 1.5) * (1 - Math.abs(light - 0.5) * 1.2) })
    }
    if (list.length === 0) return
    list.sort(function(a, b) { return b.score - a.score })
    var first = list[0].c
    var second = null
    for (var j = 1; j < list.length; j++) {
      var o = list[j].c
      if (Math.abs(o.r - first.r) + Math.abs(o.g - first.g) + Math.abs(o.b - first.b) > 0.35) { second = o; break }
    }
    var h1 = first.hslHue < 0 ? 0 : first.hslHue
    var s1 = first.hslHue < 0 ? 0 : Math.min(0.8, Math.max(first.hslSaturation, 0.35))
    root.artColor = Qt.hsla(h1, s1, 0.28, 1)
    if (second) {
      var h2 = second.hslHue < 0 ? h1 : second.hslHue
      root.artColor2 = Qt.hsla(h2, Math.min(0.5, Math.max(second.hslSaturation * 0.6, 0.2)), 0.2, 1)
    } else {
      root.artColor2 = Qt.hsla(h1, s1 * 0.7, 0.16, 1)
    }
  }

  Timer {
    running: root.activePlayer && root.activePlayer.isPlaying
    interval: 1000
    repeat: true
    onTriggered: if (root.activePlayer) root.activePlayer.positionChanged()
  }

  visible: hasMedia
  implicitWidth: hasMedia ? row.implicitWidth + Style.space(22) : 0
  implicitHeight: barSize

  Item {
    id: island
    anchors.fill: parent
    anchors.topMargin: Style.space(3)
    anchors.bottomMargin: Style.space(3)

    readonly property bool hasCover: cover.status === Image.Ready
    clip: true

    // Fallback pill: dominant colour (or neutral) until/unless the cover loads.
    Rectangle {
      anchors.fill: parent
      radius: height / 2
      color: root.hasArtColor ? root.artColor : Qt.rgba(root.bar.barForeground.r, root.bar.barForeground.g, root.bar.barForeground.b, 0.1)
      Behavior on color { ColorAnimation { duration: 500 } }
      visible: !root.faviconMode
    }

    // Favicon mode: palette gradient instead of a blurred cover.
    Rectangle {
      anchors.fill: parent
      radius: height / 2
      visible: root.faviconMode && root.artColor2.a > 0
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: root.artColor }
        GradientStop { position: 1.0; color: root.artColor2 }
      }
    }

    Item {
      id: coverSource
      anchors.fill: parent
      visible: false
      layer.enabled: true
      layer.smooth: true

      Image {
        id: cover
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        smooth: true
        source: root.coverUrl
      }

      // Darken so the white text stays readable on light covers.
      Rectangle {
        anchors.fill: parent
        color: Qt.rgba(0, 0, 0, 0.5)
      }
    }

    Rectangle {
      id: coverMask
      anchors.fill: parent
      radius: height / 2
      color: "white"
      visible: false
      layer.enabled: true
    }

    MultiEffect {
      anchors.fill: parent
      source: coverSource
      blurEnabled: true
      blur: 1.0
      blurMax: 48
      autoPaddingEnabled: false
      saturation: 0.25
      maskEnabled: true
      maskSource: coverMask
      maskThresholdMin: 0.5
      maskSpreadAtMin: 1.0
      opacity: island.hasCover ? 1 : 0
      Behavior on opacity { NumberAnimation { duration: 500 } }
    }
  }

  Row {
    id: row
    z: 1
    anchors.centerIn: parent
    spacing: Style.space(10)

    Loader {
      id: appIcon
      active: root.hasSource
      width: Math.round(Style.font.body * 1.3)
      height: width
      anchors.verticalCenter: parent.verticalCenter
      sourceComponent: Item {
        Image {
          id: appImg
          anchors.fill: parent
          fillMode: Image.PreserveAspectFit
          sourceSize.width: width * Screen.devicePixelRatio
          sourceSize.height: height * Screen.devicePixelRatio
          source: root.faviconMode ? root.faviconUrl : root.source.icon
          asynchronous: true
          smooth: true
          visible: status === Image.Ready
        }
        Text {
          anchors.centerIn: parent
          text: root.source.iconGlyph || "󰝚"
          color: root.islandFg
          font.family: root.bar ? root.bar.fontFamily : ""
          font.pixelSize: Style.font.body
          visible: root.source.icon === "" || appImg.status !== Image.Ready
        }
      }
    }

    Repeater {
      model: [
        { icon: "󰒮", action: "previous", enabled: !!root.activePlayer && root.activePlayer.canGoPrevious },
        { icon: root.playIcon, action: "playPause", enabled: true, main: true },
        { icon: "󰒭", action: "next", enabled: !!root.activePlayer && root.activePlayer.canGoNext }
      ]
      delegate: Text {
        id: btn
        required property var modelData
        anchors.verticalCenter: parent.verticalCenter
        text: modelData.icon
        color: root.islandFg
        opacity: !modelData.enabled ? 0.35 : (btnArea.containsMouse ? 1.0 : 0.8)
        font.family: root.bar ? root.bar.fontFamily : ""
        font.pixelSize: modelData.main ? Style.font.body + 2 : Style.font.body
        MouseArea {
          id: btnArea
          anchors.fill: parent
          anchors.margins: -Style.space(3)
          hoverEnabled: true
          enabled: modelData.enabled
          cursorShape: Qt.PointingHandCursor
          onClicked: if (root.mediaService) root.mediaService.runAction(modelData.action, false)
        }
      }
    }

    Item {
      id: scrollClip
      width: Math.min(root.maxLabelWidth, labelText.implicitWidth)
      height: Style.font.body + 6
      clip: true
      anchors.verticalCenter: parent.verticalCenter
      visible: !root.bar.vertical && (root.title !== "" || root.artist !== "")

      Text {
        id: labelText
        text: root.title + (root.artist ? " · " + root.artist : "")
        color: root.islandFg
        font.family: root.bar.fontFamily
        font.pixelSize: Style.font.body
        anchors.verticalCenter: parent.verticalCenter

        property bool needsScroll: implicitWidth > scrollClip.width

        NumberAnimation on x {
          id: scrollAnim
          running: labelText.needsScroll && !root.bar.vertical
          loops: Animation.Infinite
          duration: Math.max(6000, labelText.implicitWidth * 25)
          from: scrollClip.width
          to: -labelText.implicitWidth
          easing.type: Easing.Linear
        }

        onTextChanged: {
          x = 0
          if (needsScroll) scrollAnim.restart()
        }

        onNeedsScrollChanged: {
          if (needsScroll) scrollAnim.restart()
          else x = 0
        }

        Connections {
          target: root.activePlayer
          function onTrackTitleChanged() {
            labelText.x = 0
            if (labelText.needsScroll) scrollAnim.restart()
          }
          function onTrackArtistChanged() {
            labelText.x = 0
            if (labelText.needsScroll) scrollAnim.restart()
          }
        }
      }
    }
  }

  MouseArea {
    anchors.fill: parent
    hoverEnabled: true
    cursorShape: root.activePlayer ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton

    onClicked: function(mouse) {
      if (!root.activePlayer) return
      if (mouse.button === Qt.MiddleButton) {
        if (root.mediaService) root.mediaService.runAction("next", false)
      } else if (mouse.button === Qt.LeftButton) {
        root.popupOpen = !root.popupOpen
      } else {
        if (root.mediaService) root.mediaService.runAction("playPause", false)
      }
    }
    onWheel: function(wheel) {
      if (!root.activePlayer) return
      if (wheel.angleDelta.y > 0 && root.mediaService) root.mediaService.runAction("previous", false)
      else if (wheel.angleDelta.y < 0 && root.mediaService) root.mediaService.runAction("next", false)
    }
    onEntered: if (root.bar) root.bar.showTooltip(root, root.hasMedia ? (root.title + (root.artist ? " — " + root.artist : "")) : "")
    onExited: if (root.bar) root.bar.hideTooltip(root)
  }

  PopupCard {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(320))
    contentHeight: popup.fittedContentHeight(column.implicitHeight)

    Column {
      id: column
      anchors.fill: parent
      spacing: Style.space(10)

      Item {
        id: bgContainer
        property real aspectRatio: 16 / 8
        width: parent.width
        height: width / aspectRatio

        Item {
          id: bgSource
          anchors.fill: parent
          visible: false
          layer.enabled: true
          layer.smooth: true

          Image {
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            source: root.coverUrl
            visible: source !== ""
          }

          Text {
            anchors.centerIn: parent
            text: "󰝚"
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.displayLarge
            opacity: 0.3
            visible: !root.activePlayer || root.coverUrl === ""
          }

          Rectangle {
            anchors.fill: parent
            gradient: Gradient {
              orientation: Gradient.Horizontal
              GradientStop { position: 0.0; color: Qt.rgba(0, 0, 0, 0.55) }
              GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.25) }
            }
          }

        }

        Item {
          id: bgMask
          anchors.fill: parent
          visible: false
          layer.enabled: true
          layer.smooth: true

          Rectangle {
            anchors.fill: parent
            radius: 9
            color: "white"
          }
        }

        MultiEffect {
          anchors.fill: parent
          source: bgSource
          maskEnabled: true
          maskSource: bgMask
          maskThresholdMin: 0.5
          maskSpreadAtMin: 1.0
        }

        Column {
          id: bgColumn
          anchors.left: parent.left
          anchors.right: parent.right
          anchors.top: parent.top
          anchors.margins: Style.space(10)
          spacing: Style.space(8)

          Column {
            spacing: Style.space(8)
            width: parent.width

            Column {
              spacing: Style.space(4)
              width: parent.width - sourceBadge.width - Style.space(12)

              Text {
                text: root.title
                color: "white"
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.title
                font.bold: true
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignLeft
                width: parent.width
              }

              Text {
                text: root.artist
                color: "#cccccc"
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignLeft
                width: parent.width
                visible: text !== ""
              }

              Text {
                text: root.activePlayer && root.activePlayer.trackAlbum ? root.activePlayer.trackAlbum : ""
                color: "#cccccc"
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
                elide: Text.ElideRight
                horizontalAlignment: Text.AlignLeft
                width: parent.width
                visible: text !== ""
              }
            }
          }

        }

        Item {
          id: mediaControls
          anchors.horizontalCenter: parent.horizontalCenter
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.space(10)
          width: parent.width
          height: buttonsRow.height + (progressColumn.visible ? progressColumn.implicitHeight + Style.space(2) : 0)

          Row {
            id: buttonsRow
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            width: Style.space(170)
            height: Style.space(34)
            spacing: Style.space(6)

            Button {
              width: Style.space(28)
              height: Style.space(34)
              iconText: "󰒝"
              foreground: "white"
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY
              active: root.activePlayer && root.activePlayer.shuffle
              enabled: root.activePlayer && root.activePlayer.shuffleSupported
              opacity: !enabled ? 0.4 : (active ? 1.0 : 0.6)
              tooltipText: root.activePlayer && root.activePlayer.shuffle ? "Shuffle on" : "Shuffle off"
              onClicked: if (root.mediaService) root.mediaService.runAction("shuffle", false, root.mediaService.playerKey(root.activePlayer))
            }

            Button {
              width: Style.space(28)
              height: Style.space(34)
              iconText: "󰒮"
              foreground: "white"
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY
              enabled: root.activePlayer && root.activePlayer.canGoPrevious
              opacity: enabled ? 1.0 : 0.4
              onClicked: if (root.mediaService) root.mediaService.runAction("previous", false, root.mediaService.playerKey(root.activePlayer))
            }

            Button {
              width: Style.space(34)
              height: Style.space(34)
              iconText: root.activePlayer && root.activePlayer.isPlaying ? "󰏤" : "󰐊"
              foreground: "white"
              horizontalPadding: Style.spacing.panelGap
              verticalPadding: Style.spacing.controlPaddingY
              iconSize: Style.font.iconLarge
              enabled: root.activePlayer && (root.activePlayer.canTogglePlaying || root.activePlayer.canPlay || root.activePlayer.canPause)
              opacity: enabled ? 1.0 : 0.4
              onClicked: if (root.mediaService) root.mediaService.runAction("playPause", false, root.mediaService.playerKey(root.activePlayer))
            }

            Button {
              width: Style.space(28)
              height: Style.space(34)
              iconText: "󰒭"
              foreground: "white"
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY
              enabled: root.activePlayer && root.activePlayer.canGoNext
              opacity: enabled ? 1.0 : 0.4
              onClicked: if (root.mediaService) root.mediaService.runAction("next", false, root.mediaService.playerKey(root.activePlayer))
            }

            Button {
              width: Style.space(28)
              height: Style.space(34)
              iconText: root.activePlayer && root.activePlayer.loopState === 1 ? "󰑘" : "󰑖"
              foreground: "white"
              horizontalPadding: Style.spacing.controlPaddingX
              verticalPadding: Style.spacing.controlPaddingY
              active: root.activePlayer && root.activePlayer.loopState !== 0
              enabled: root.activePlayer && root.activePlayer.loopSupported
              opacity: !enabled ? 0.4 : (active ? 1.0 : 0.6)
              tooltipText: root.mediaService ? root.mediaService.loopLabel(root.activePlayer ? root.activePlayer.loopState : 0) : ""
              onClicked: if (root.mediaService) root.mediaService.runAction("loop", false, root.mediaService.playerKey(root.activePlayer))
            }
          }

          Column {
            id: progressColumn
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.leftMargin: Style.space(10)
            anchors.rightMargin: Style.space(10)
            visible: root.activePlayer && root.activePlayer.length > 0

            Rectangle {
              id: progressTrack
              width: parent.width
              height: 4
              radius: 2
              color: "#33ffffff"
              // >= 0 while the user drags: the fill follows the pointer and the
              // seek is only sent on release.
              property real dragRatio: -1

              Rectangle {
                id: progressFill
                property real progressRatio: progressTrack.dragRatio >= 0 ? progressTrack.dragRatio
                  : root.activePlayer && root.activePlayer.length > 0
                  ? Math.max(0, Math.min(1, root.activePlayer.position / root.activePlayer.length))
                  : 0
                width: parent.width * progressRatio
                height: parent.height
                radius: 2
                color: "white"
              }

              MouseArea {
                id: seekArea
                anchors.fill: parent
                anchors.topMargin: -Style.space(8)
                anchors.bottomMargin: -Style.space(8)
                z: 2
                enabled: !!root.activePlayer && root.activePlayer.canSeek && root.activePlayer.length > 0
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                function ratioAt(x) { return Math.max(0, Math.min(1, x / width)) }
                onPressed: function(mouse) { progressTrack.dragRatio = ratioAt(mouse.x) }
                onPositionChanged: function(mouse) { if (pressed) progressTrack.dragRatio = ratioAt(mouse.x) }
                onCanceled: progressTrack.dragRatio = -1
                onReleased: function(mouse) {
                  var ratio = ratioAt(mouse.x)
                  progressTrack.dragRatio = -1
                  if (root.activePlayer) root.activePlayer.position = ratio * root.activePlayer.length
                }
              }

              Canvas {
                id: progressWave
                anchors.left: parent.left
                width: progressFill.width
                height: Style.space(8)
                y: -height
                clip: true
                antialiasing: true
                opacity: 0.5
                z: 1
                visible: root.activePlayer && root.activePlayer.isPlaying
                property real phase: 0

                NumberAnimation on phase {
                  running: root.activePlayer && root.activePlayer.isPlaying
                  from: 0
                  to: Math.PI * 2
                  duration: 1700
                  loops: Animation.Infinite
                }

                onPhaseChanged: requestPaint()

                onPaint: {
                  var context = getContext("2d")
                  context.clearRect(0, 0, width, height)

                  function wave(amplitude, length, offset, color) {
                    context.beginPath()
                    context.moveTo(0, height)
                    for (var x = 0; x <= width; x += 2) {
                      var y = height / 2 + Math.sin((x / length) * Math.PI * 2 + phase + offset) * amplitude
                      context.lineTo(x, y)
                    }
                    context.lineTo(width, height)
                    context.closePath()
                    var fade = context.createLinearGradient(0, 0, width, 0)
                    fade.addColorStop(0, "rgba(255, 255, 255, 0)")
                    fade.addColorStop(0.14, color)
                    fade.addColorStop(0.86, color)
                    fade.addColorStop(1, "rgba(255, 255, 255, 0)")
                    context.fillStyle = fade
                    context.fill()
                  }

                  wave(height * 0.38, Math.max(18, width * 0.7), 0, "rgba(255, 255, 255, 0.9)")
                  wave(height * 0.28, Math.max(14, width * 0.45), Math.PI, "rgba(255, 255, 255, 0.55)")
                }
              }
            }

            Row {
              width: parent.width
              Text {
                id: elapsedText
                text: root.formatTime(root.activePlayer
                  ? (progressTrack.dragRatio >= 0 ? progressTrack.dragRatio * root.activePlayer.length : root.activePlayer.position)
                  : 0)
                color: "#cccccc"
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
              }

              Item { width: parent.width - elapsedText.implicitWidth - totalText.implicitWidth; height: 1 }

              Text {
                id: totalText
                text: root.formatTime(root.activePlayer ? root.activePlayer.length : 0)
                color: "#cccccc"
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.caption
              }
            }
          }
        }

        // Source badge — pill with the audio source's name in the card's
        // top-right corner. Clicking it focuses the source app's window.
        Item {
          id: sourceBadge
          property bool hovered: false
          width: Math.min(Style.space(104), badgeContent.implicitWidth + Style.space(14))
          height: Style.space(26)
          anchors.top: parent.top
          anchors.right: parent.right
          anchors.margins: Style.space(8)
          visible: root.hasSource

          Rectangle {
            anchors.fill: parent
            radius: Style.spacing.labelGap
            color: sourceBadge.hovered ? Qt.rgba(0, 0, 0, 0.35) : Qt.rgba(0, 0, 0, 0)
            // border.color: Qt.rgba(1, 1, 1, 0.18)
            // border.width: 1
            Behavior on color { ColorAnimation { duration: 120 } }
          }

          Row {
            id: badgeContent
            anchors.centerIn: parent
            spacing: Style.space(5)

            Loader {
              id: sourceIcon
              active: root.hasSource
              width: Math.round(Style.font.caption * 1.3)
              height: Math.round(Style.font.caption * 1.3)
              anchors.verticalCenter: parent.verticalCenter
              sourceComponent: Item {
                Image {
                  anchors.fill: parent
                  fillMode: Image.PreserveAspectFit
                  sourceSize.width: width * Screen.devicePixelRatio
                  sourceSize.height: height * Screen.devicePixelRatio
                  source: root.source.icon
                  asynchronous: true
                  smooth: true
                  visible: status === Image.Ready
                }

                Text {
                  anchors.centerIn: parent
                  text: root.source.iconGlyph || "󰝚"
                  color: "white"
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.caption
                  visible: root.source.icon === "" || parent.children[0].status !== Image.Ready
                }
              }
            }

            Text {
              id: badgeText
              text: root.source ? root.source.label : ""
              color: "white"
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 0.4
              elide: Text.ElideRight
              width: Math.min(implicitWidth, Style.space(72))
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: sourceBadge.hovered = containsMouse
            onClicked: root.focusSource()
            onEntered: if (root.bar && root.source) root.bar.showTooltip(root, root.source.label + " · click to focus")
            onExited: if (root.bar) root.bar.hideTooltip(root)
          }
        }
      }

      PanelSeparator {
        visible: root.sourcePlayers.length > 1
        foreground: root.bar.foreground
      }

      Column {
        id: sourceList
        visible: root.sourcePlayers.length > 1
        width: parent.width
        spacing: Style.space(4)

        Repeater {
          model: root.sourcePlayers

          BorderSurface {
            id: sourceRow
            required property var modelData

            readonly property var player: modelData
            readonly property bool selected: root.activePlayer && player
              && root.mediaService.playerKey(root.activePlayer) === root.mediaService.playerKey(player)
            readonly property string sourceTitle: player ? (player.trackTitle || player.identity || player.desktopEntry || "Media source") : "Media source"
            readonly property string sourceDetail: player && player.trackArtist ? player.trackArtist : (player && player.identity ? player.identity : "")

            readonly property var sourceStreams: root.mediaService ? root.mediaService.playbackStreamsForPlayer(player) : []
            readonly property var sourceSink: sourceStreams.length > 0 ? root.mediaService.sinkForStream(sourceStreams[0]) : null
            readonly property string sourceSinkName: sourceSink ? String(sourceSink.name) : ""
            readonly property string sourceSinkLabel: sourceSink && root.mediaService ? root.mediaService.sinkLabel(sourceSink) : ""
            readonly property bool canRoute: root.mediaService
              && root.mediaService.sinks.length > 1
              && sourceStreams.length > 0

            readonly property var sinkOptions: {
              var list = []
              if (!root.mediaService) return list
              var sinks = root.mediaService.sinks
              for (var i = 0; i < sinks.length; i++)
                list.push({ value: String(sinks[i].name), label: root.mediaService.sinkLabel(sinks[i]) })
              return list
            }

            // Clicking the row body only selects this source (the card and
            // the highlight follow it) without touching playback: a playing
            // source keeps playing and the selected one stays paused.
            // Play/pause happens only through the explicit per-source toggle
            // (the play icon in the row).
            function switchToSource() {
              if (!root.mediaService) return
              root.mediaService.selectPlayer(root.mediaService.playerKey(player))
            }

            // Toggles only this source's playback (switching away from the
            // playing one when this source takes over).
            function togglePlay() {
              if (!root.mediaService) return
              var svc = root.mediaService
              if (player.isPlaying) {
                svc.pausePlayer(player)
                return
              }
              svc.selectPlayer(svc.playerKey(player))
              if (svc.activePlayer && svc.activePlayer !== player && svc.activePlayer.isPlaying)
                svc.pausePlayer(svc.activePlayer)
              svc.playPlayer(player)
            }

            width: sourceList.width
            height: sourceInner.implicitHeight + (sinkMenu.visible ? sinkMenu.height + Style.space(4) : 0) + Style.space(10)
            radius: Style.spacing.labelGap
            color: selected ? Style.selectedFillFor(root.bar.foreground, Color.accent) : "transparent"
            borderSpec: selected ? Border.controlSpec("normal", root.bar.foreground, Color.accent) : Border.none()

            // Declared first so the sink button and its option list (later
            // siblings) receive their own clicks; non-interactive content
            // passes through to this one.
            MouseArea {
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              onClicked: {
                root.openSinkMenu = ""
                sourceRow.switchToSource()
              }
            }

            Row {
              id: sourceInner
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              anchors.leftMargin: sourceRow.borderLeft + Style.space(8)
              anchors.rightMargin: sourceRow.borderRight + Style.space(8)
              anchors.topMargin: sourceRow.borderTop + Style.space(5)
              spacing: Style.space(8)

              Text {
                text: sourceRow.player && sourceRow.player.isPlaying ? "󰏤" : "󰐊"
                color: root.bar.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.body
                width: Style.space(18)
                horizontalAlignment: Text.AlignHCenter
                anchors.verticalCenter: parent.verticalCenter

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    root.openSinkMenu = ""
                    sourceRow.togglePlay()
                  }
                }
              }

              Column {
                width: parent.width - Style.space(26) - (sinkButton.visible ? sinkButton.width + Style.space(8) : 0)
                spacing: Style.space(1)
                anchors.verticalCenter: parent.verticalCenter

                Text {
                  text: sourceRow.sourceTitle
                  color: root.bar.foreground
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                  font.bold: sourceRow.selected
                  elide: Text.ElideRight
                  width: parent.width
                }

                Text {
                  text: sourceRow.sourceDetail
                  color: Qt.darker(root.bar.foreground, 1.5)
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                  width: parent.width
                  visible: text !== ""
                }
              }

              BorderSurface {
                id: sinkButton
                visible: sourceRow.canRoute
                width: Style.space(116)
                height: Style.space(26)
                radius: Style.cornerRadius
                anchors.verticalCenter: parent.verticalCenter
                color: Style.controlFill(false, sinkButtonHover.hovered, root.bar.foreground, Color.accent)
                borderSpec: Border.controlSpec(sinkButtonHover.hovered ? "hover-cursor" : "normal", root.bar.foreground, Color.accent)

                Text {
                  anchors.left: parent.left
                  anchors.right: chevron.left
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.leftMargin: sinkButton.borderLeft + Style.space(6)
                  anchors.rightMargin: Style.space(4)
                  text: sourceRow.sourceSinkLabel || "—"
                  color: root.bar.foreground
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                }

                Text {
                  id: chevron
                  anchors.right: parent.right
                  anchors.verticalCenter: parent.verticalCenter
                  anchors.rightMargin: sinkButton.borderRight + Style.space(5)
                  text: "󰅀"
                  color: Qt.darker(root.bar.foreground, 1.2)
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.body
                }

                HoverHandler { id: sinkButtonHover }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    var key = root.mediaService ? root.mediaService.playerKey(sourceRow.player) : ""
                    root.openSinkMenu = root.openSinkMenu === key ? "" : key
                  }
                }
              }
            }

            Column {
              id: sinkMenu
              visible: root.openSinkMenu === (root.mediaService ? root.mediaService.playerKey(sourceRow.player) : "")
              height: visible ? implicitHeight : 0
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: sourceInner.bottom
              anchors.topMargin: Style.space(4)
              anchors.leftMargin: sourceRow.borderLeft + Style.space(8)
              anchors.rightMargin: sourceRow.borderRight + Style.space(8)
              spacing: Style.space(2)

              Repeater {
                width: parent.width
                model: sourceRow.sinkOptions

                BorderSurface {
                  required property var modelData
                  width: parent.width
                  height: Style.space(24)
                  radius: Style.spacing.labelGap
                  color: optionHover.hovered ? Style.hoverFillFor(root.bar.foreground, Color.accent) : "transparent"
                  borderSpec: Border.none()

                  Text {
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: Style.space(8)
                    anchors.rightMargin: Style.space(8)
                    text: modelData.label
                    color: modelData.value === sourceRow.sourceSinkName ? Color.accent : root.bar.foreground
                    font.family: root.bar.fontFamily
                    font.pixelSize: Style.font.caption
                    font.bold: modelData.value === sourceRow.sourceSinkName
                    elide: Text.ElideRight
                  }

                  HoverHandler { id: optionHover }

                  MouseArea {
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (root.mediaService) root.mediaService.moveStreamsToSink(sourceRow.player, modelData.value)
                      root.openSinkMenu = ""
                    }
                  }
                }
              }
            }
          }
        }
      }
    }
  }
}
