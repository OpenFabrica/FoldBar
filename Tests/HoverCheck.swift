import CoreGraphics

@main
struct HoverCheck {
    static func main() {
        var region = HoverRegion()
        let collapsed = CGRect(x: 600,y: 0,width: 28,height: 22)
        let normal = CGRect(x: 480,y: 0,width: 148,height: 22)
        let moved = CGRect(x: 430,y: 0,width: 148,height: 22)
        func sample(_ x: CGFloat, _ y: CGFloat, _ frame: CGRect, _ t: Double) -> Bool {
            region.update(pointer: .init(x: x,y: y),item: frame,overPanel: false,pinned: false,
                          now:t,openDelay:0.12,closeDelay:0.28)
        }
        precondition(!sample(611,10,collapsed,0))
        precondition(sample(611,10,collapsed,0.13))
        // Width negotiation can move the window away on every other poll.
        for i in 1...120 {
            precondition(sample(611,10,i.isMultiple(of: 2) ? moved : .null, Double(i)))
        }
        precondition(sample(490,11,normal,121))
        precondition(sample(490,11,.null,124))
        precondition(sample(511,53,moved,125))
        precondition(!sample(511,53,moved,126))
        // Moving the item underneath a stationary pointer must not reopen it.
        precondition(!sample(511,53,moved.offsetBy(dx:0,dy:45),127))
        precondition(!sample(611,11,collapsed,128))
        precondition(sample(611,11,collapsed,129))
        print("静止指针、窗口重排/短暂隐藏、跨槽及离开后的重入检查通过")
    }
}
