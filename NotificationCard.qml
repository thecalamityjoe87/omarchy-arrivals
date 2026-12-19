import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// One notification: what it said, when, its screenshot and its buttons.
// Clicking it does what clicking the toast would have.
Rectangle {
  id: root

  property var entry: null
  property bool fresh: false
  property bool clickable: false
  property bool current: false
  property string timeText: ""
  signal activated()
  signal actionPressed(int index)
  signal cleared()

  readonly property color ink: Commons.Color.popups.text
  readonly property bool hot: hover.hovered || current

  implicitHeight: column.implicitHeight + Style.space(9) * 2
  radius: Style.cornerRadius
  color: hot ? Style.hoverFillFor(ink, Commons.Color.accent) : Style.normalFillFor(ink, Commons.Color.accent)

  HoverHandler { id: hover }

  MouseArea {
    anchors.fill: parent
    cursorShape: root.clickable ? Qt.PointingHandCursor : Qt.ArrowCursor
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    onClicked: function(mouse) {
      if (mouse.button === Qt.MiddleButton) root.cleared()
      else if (root.clickable) root.activated()
    }
  }

  Column {
    id: column
    anchors.left: parent.left
    anchors.right: parent.right
    anchors.top: parent.top
    anchors.margins: Style.space(9)
    anchors.leftMargin: Style.space(11)
    anchors.rightMargin: Style.space(11)
    spacing: Style.space(3)

    Item {
      width: parent.width
      height: Math.max(title.implicitHeight, clear.implicitHeight)

      Rectangle {
        id: dot
        visible: root.fresh
        width: root.fresh ? Style.space(6) : 0
        height: width
        radius: width / 2
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter
        color: root.entry && root.entry.urgency === 2 ? Commons.Color.urgent : Commons.Color.accent
      }
      Text {
        id: title
        anchors.left: dot.right
        anchors.leftMargin: root.fresh ? Style.space(7) : 0
        anchors.right: time.left
        anchors.rightMargin: Style.space(8)
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        elide: Text.ElideRight
        maximumLineCount: 1
        text: root.entry ? (root.entry.summary || root.entry.body).replace(/\n/g, " ") : ""
        color: root.ink
        font.family: Style.font.family
        font.pixelSize: Style.font.body
        font.weight: Font.DemiBold
      }
      // The time gives its place to the clear button under the pointer.
      Text {
        id: time
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        textFormat: Text.PlainText
        text: root.timeText
        opacity: root.hot ? 0 : 0.6
        color: root.ink
        font.family: Style.font.family
        font.pixelSize: Style.font.caption
      }
      Button {
        id: clear
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        iconText: "\u{F0156}"
        iconSize: Style.font.body
        horizontalPadding: Style.space(4)
        verticalPadding: Style.space(1)
        foreground: root.ink
        opacity: root.hot ? 1 : 0
        onClicked: root.cleared()
      }
    }

    Text {
      width: parent.width
      visible: text !== ""
      textFormat: Text.PlainText
      wrapMode: Text.Wrap
      elide: Text.ElideRight
      maximumLineCount: 4
      text: root.entry && root.entry.summary ? root.entry.body : ""
      color: root.ink
      opacity: 0.8
      font.family: Style.font.family
      font.pixelSize: Style.font.bodySmall
    }

    Item {
      width: parent.width
      // A picture deleted since takes no room.
      visible: !!root.entry && root.entry.picture !== "" && picture.status !== Image.Error
      height: visible ? Style.space(100) : 0

      Image {
        id: picture
        anchors.fill: parent
        anchors.topMargin: Style.space(4)
        horizontalAlignment: Image.AlignLeft
        fillMode: Image.PreserveAspectFit
        sourceSize.height: Style.space(96) * 2
        asynchronous: true
        cache: false
        source: root.entry && root.entry.picture ? Util.fileUrl(root.entry.picture) : ""
      }
    }

    Row {
      visible: !!root.entry && root.entry.execActions.length > 0
      topPadding: Style.space(4)
      spacing: Style.space(6)

      Repeater {
        model: root.entry ? root.entry.execActions : []
        Button {
          required property var modelData
          required property int index
          text: modelData.label
          fontSize: Style.font.bodySmall
          verticalPadding: Style.space(3)
          bordered: true
          foreground: root.ink
          onClicked: root.actionPressed(index)
        }
      }
    }
  }
}
