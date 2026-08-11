String getFormattedLink(
    String sessionid,
    bool angleBrackets,
    int linkType,
    bool appendTeamNames,
    Map<String, dynamic> orangeVRMLTeamInfo,
    Map<String, dynamic> blueVRMLTeamInfo) {
  if (sessionid == null) sessionid = '**********************';

  String link = "";

  switch (linkType) {
    case 0:
      link = "https://echo.taxi/spark://c/$sessionid";
      break;
    case 1:
      link = "https://echo.taxi/spark://j/$sessionid";
      break;
    case 2:
      link = "https://echo.taxi/spark://s/$sessionid";
      break;
    default:
      link = "https://echo.taxi/spark://c/$sessionid";
      break;
  }

  return link;
}
