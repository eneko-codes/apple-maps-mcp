import MapKit

public enum Configuration {
    public static let mapItemLimitRange = 1...30
    public static let defaultMapItemLimit = 10

    public static let completionLimitRange = 1...100
    public static let defaultCompletionLimit = 25

    public static let stepLimitRange = 1...100
    public static let defaultStepLimit = 30

    public static let coordinateLimitRange = 1...500
    public static let defaultCoordinateLimit = 150

    public static let offsetRange = 0...10_000_000

    public static let maxRadius = Double(MKLocalPointsOfInterestRequest.maxRadius)
    public static let radiusRange = 1.0...maxRadius

    public static let latitudeRange = -90.0...90.0
    public static let longitudeRange = -180.0...180.0
    public static let greatestLatitudeDelta = 180.0
    public static let greatestLongitudeDelta = 360.0
    public static let smallestDelta = 0.000_01
    public static let cameraDistanceRange = 1.0...100_000_000.0
    public static let pitchRange = 0.0...90.0
    public static let headingRange = 0.0...360.0

    public static let imageSideRange = 64...1568
    public static let defaultImageWidth = 800
    public static let defaultImageHeight = 600
    public static let longestImageBytes = 1_500_000
    public static let longestImageMegabytes = Double(longestImageBytes) / 1_000_000

    public static let mostOpenedMapItems = 20
    public static let mostOpenedWithDirections = 2

    public static let keptResponses = 8
    public static let responseLifetime = Duration.seconds(300)

    public static let callTimeout = Duration.seconds(60)
    public static let completionWait = Duration.seconds(15)
    public static let completionSettle = 0.4

    public static let failureWidth = 500
}
