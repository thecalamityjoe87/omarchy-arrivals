import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The app a stack of notifications came from, with a button to clear them all.
Item {
  id: root

  property string name: ""
  property string iconSource: ""
  property string glyph: ""
  property string clearText: ""
  signal cleared()

  implicitHeight: Style.space(28)

  HoverHandler { id: hover }

  Item {
    id: mark
    width: Style.space(18)
    height: width
    anchors.left: parent.left
    anchors.verticalCenter: parent.verticalCenter

    Image {
      id: picture
      anchors.fill: parent
      source: root.iconSource
      sourceSize: Qt.size(64, 64)
      fillMode: Image.PreserveAspectFit
      asynchronous: true
      visible: status === Image.Ready
    }
    Text {
      anchors.centerIn: parent
      visible: !picture.visible
      textFormat: Text.PlainText
      text: root.glyph || "\u{F009A}"
      // Omarchy's own marks share code points with Nerd Font's, so they are
      // drawn from its font by name.
      font.family: /^[\ue900-\ue9ff]/.test(text) ? "omarchy" : Style.font.family
      font.pixelSize: Style.font.icon
      color: Commons.Color.popups.text
    }
  }

  Text {
    anchors.left: mark.right
    anchors.leftMargin: Style.space(8)
    anchors.right: clear.left
    anchors.rightMargin: Style.space(8)
    anchors.verticalCenter: parent.verticalCenter
    textFormat: Text.PlainText
    elide: Text.ElideRight
    text: root.name
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
    font.bold: true
  }

  Button {
    id: clear
    anchors.right: parent.right
    anchors.verticalCenter: parent.verticalCenter
    iconText: "\u{F0156}"
    iconSize: Style.font.body
    horizontalPadding: Style.space(6)
    verticalPadding: Style.space(3)
    foreground: Commons.Color.popups.text
    opacity: hover.hovered ? 1 : 0.4
    // An app's name is the sender's text, and the tooltip may read markup.
    tooltipText: root.clearText.replace(/[<>&]/g, "")
    onClicked: root.cleared()
  }
}
